import SwiftUI

// MARK: - Religion in the city window

extension FaithForm {
    var tint: Color { switch self { case .spirits: return Theme.green; case .idols: return Theme.coral; case .gods: return Theme.amber; case .one: return Theme.cyan } }
}

/// What the people of a city believe, where they worship, what is on today, and the way to bring them something new.
struct CityFaithCard: View {
    let city: City, faiths: [Faith], layout: CityMapLayout?, snapshot: CityMapSnapshot, day: Double, introduce: () -> Void, teach: (Faith) -> Void, record: () -> Void, canonize: (Faith) -> Void
    private var era: Int { min(13, max(layout?.foundingEra ?? 0, Int(snapshot.development))) }
    private var today: [CityFeast] {
        guard let l = layout else { return [] }
        return CityFeast.calendar(day: snapshot.growDay, worship: l.worship, population: snapshot.population, era: era, sun: CityHours.sun(latitude: snapshot.latitude, day: snapshot.growDay, hot: snapshot.temperatureC > 26), seed: l.seed, preacher: l.preacher, herald: l.herald)
    }
    private func clock(_ h: Float) -> String { String(format: "%d:%02d", Int(h), Int(h * 60) % 60 / 5 * 5) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("RELIGION").font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
            if (city.faiths ?? []).count > 1 { GeometryReader { g in HStack(spacing: 2) { ForEach(city.faiths ?? [], id: \.faith) { s in RoundedRectangle(cornerRadius: 2).fill(FaithPalette.tint(s.faith, order)).frame(width: max(2, (g.size.width - 2 * CGFloat((city.faiths ?? []).count - 1)) * s.share)) } } }.frame(height: 8).clipped() }
            ForEach(city.faiths ?? [], id: \.faith) { s in if let f = faiths.first(where: { $0.id == s.faith }) { row(f, s) } }
            if (city.faiths ?? []).isEmpty { Text("These people share no belief yet.").font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(Theme.dim) }
            let list = today; if !list.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("TODAY").font(.system(size: 7.6, weight: .bold, design: .rounded)).tracking(1.1).foregroundColor(Theme.faint)
                    ForEach(list.indices, id: \.self) { i in let q = list[i], hour = Float(snapshot.localSeconds / 3600), on = hour >= q.hour && hour < q.hour + q.span / 3600
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(clock(q.hour)).monospacedDigit().foregroundColor(on ? Theme.green : Theme.faint).frame(width: 34, alignment: .trailing)
                            Text(q.title + " · " + q.place).foregroundColor(on ? Theme.text : hour > q.hour ? Theme.faint : Theme.dim).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0); if on { Text("now").foregroundColor(Theme.green) }
                        }.font(.system(size: 9.8, weight: .semibold, design: .rounded))
                    }
                }
            }
            Button(action: record) {
                HStack(spacing: 5) { Image(systemName: "chart.xyaxis.line").font(.system(size: 10)); Text("Followers since \(civilYearLabel(elapsedDays: city.census?.first?.day ?? day))") }
                    .font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.text).frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.07))).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button(action: introduce) {
                HStack(spacing: 5) { Image(systemName: "sparkles").font(.system(size: 10)); Text("Introduce a new religion") }
                    .font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan).frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.cyan.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.cyan.opacity(0.35), lineWidth: 0.8)).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
    }
    private var order: [UUID] { FaithPalette.order(city) }
    private func row(_ f: Faith, _ s: FaithShare) -> some View {
        let tint = FaithPalette.tint(f.id, order)
        let w = layout?.worship.first { $0.faith == f.id }, place = w.map { snapshot.growDay - $0.begun < (era == 0 ? 40 : 200) * (snapshot.population < 500 ? 1 : 2) ? "Building \(Self.a(f.place(era: era)))" : f.place(era: era).prefix(1).uppercased() + f.place(era: era).dropFirst() } ?? "No place of worship here yet"
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: f.form.symbol).font(.system(size: 11)).foregroundColor(tint).frame(width: 15)
                Text(f.name).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2); Text(faithPercent(s.share)).font(.system(size: 12, weight: .heavy, design: .rounded)).monospacedDigit().foregroundColor(Theme.text)
                Button { teach(f) } label: { Image(systemName: "pencil").font(.system(size: 10, weight: .bold)).foregroundColor(Theme.dim).frame(width: 20, height: 18).contentShape(Rectangle()) }.buttonStyle(.plain).help("Teach the followers of \(f.name)")
            }
            CivProgressBar(fraction: s.share, color: tint, height: 3)
            Text("\(formatCompactNumber(max(1, s.share * city.population))) \(s.share * city.population < 1.5 ? "follower" : "followers") · \(f.form.short) · \(place)").font(.system(size: 9.2, weight: .semibold, design: .rounded)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            let t = f.teachings.map(\.title) + (f.sayings ?? []).map { "“\($0)”" }; if !t.isEmpty { Text(t.joined(separator: " · ")).font(.system(size: 9, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
            if let h = f.saint { HStack(alignment: .top, spacing: 8) { LeaderPortrait(leader: h.person, size: 40)
                VStack(alignment: .leading, spacing: 1) { Text(h.name).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.text); Text("Age \(h.person.age(on: day)) · \(h.city == city.id ? "preaching here" : "now in \(h.place)") · \(formatCompactNumber(h.won)) won over").font(.system(size: 9.2, weight: .semibold, design: .rounded)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true) } }.padding(.top, 2) }
            else if f.byPlayer == true { Button { canonize(f) } label: { Label("Choose a saint", systemImage: "person.fill.badge.plus").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan).contentShape(Rectangle()) }.buttonStyle(.plain).padding(.top, 1) }
        }
    }
    static func a(_ s: String) -> String { ("aeiou".contains(s.first ?? "x") ? "an " : "a ") + s }
}

/// What the religion window is open for.
enum FaithDesk: Equatable { case new, teach(UUID), saint(UUID), record }

/// Founds a religion, or changes what the followers of one are taught.
struct FaithDesigner: View {
    let city: City, existing: Faith?, biome: Biome, era: Int, people: [CityLeader], day: Double, done: (Faith, CityLeader?) -> Void, close: () -> Void
    /// What has been chosen and written so far.
    final class Draft: ObservableObject {
        @Published var name: String; @Published var form: FaithForm; @Published var house: FaithHouse; @Published var teachings: [FaithTeaching]; @Published var sayings: [String]; @Published var word = ""; @Published var choosing = false
        /// Whether the name is the player's own.
        var named = false
        init(_ f: Faith?, _ b: Biome) { form = f?.form ?? .one; house = f?.worship ?? FaithHistory.house(b); teachings = f?.teachings ?? []; sayings = f?.sayings ?? []; name = f?.name ?? FaithDesigner.suggest(.one) }
    }
    @StateObject fileprivate var q: Draft
    private static let most = 8

    init(city c: City, existing f: Faith?, biome b: Biome, era e: Int, people p: [CityLeader], day t: Double, picking pick: Bool = false, done d: @escaping (Faith, CityLeader?) -> Void, close x: @escaping () -> Void) {
        city = c; existing = f; biome = b; era = e; people = p; day = t; done = d; close = x; let first = Draft(f, b); first.choosing = pick; _q = StateObject(wrappedValue: first)
    }
    static func suggest(_ f: FaithForm) -> String { var r = SplitMix64(seed: UInt64.random(in: 0 ... .max)); return FaithHistory.name(f, &r) }
    private var clean: String { String(q.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }
    private func add() { let w = String(q.word.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)); if !w.isEmpty, q.sayings.count < Self.most { q.sayings.append(w) }; q.word = "" }
    private func finish(_ saint: CityLeader? = nil) {
        add(); guard !clean.isEmpty else { return }
        var f = existing ?? Faith(name: clean, form: q.form, bornDay: 0, birthplace: city.name); if existing == nil { f.house = q.form == .one ? q.house : nil }; f.teachings = q.teachings; f.sayings = q.sayings.isEmpty ? nil : q.sayings; done(f, saint)
    }
    private func head(_ s: String) -> some View { Text(s).font(.system(size: 8.6, weight: .bold, design: .rounded)).tracking(1.2).foregroundColor(Theme.faint) }
    private func tile(_ on: Bool, _ c: Color) -> some View { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? c.opacity(0.16) : Color.white.opacity(0.045)).overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? c.opacity(0.75) : Color.white.opacity(0.09), lineWidth: on ? 1.2 : 0.8)) }

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea().contentShape(Rectangle()).onTapGesture(perform: close)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(existing.map { "Teach the followers of \($0.name)" } ?? (q.choosing ? "Who will be the saint of \(clean)?" : "Introduce a new religion to \(city.name)")).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(Theme.text)
                        Text(existing == nil ? q.choosing ? "The saint preaches here first, then goes from city to city for life. Some people will listen; others never will." : "First decide what it teaches, then choose the person who spreads it. At the beginning only a handful of people follow." : "New teachings reach its followers everywhere.").font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.dim)
                    }
                    Spacer(); ModalCloseButton(action: close).keyboardShortcut(.cancelAction)
                }
                if q.choosing { ScrollView(.vertical) { SaintPicker(people: people, day: day) { finish($0) }.padding(.trailing, 8) } } else { ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 12) {
                        if existing == nil {
                            head("WHAT THEY BELIEVE IN")
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                ForEach(FaithForm.allCases) { f in
                                    Button { q.form = f; if !q.named { q.name = Self.suggest(f) } } label: {
                                        HStack(alignment: .top, spacing: 9) {
                                            Image(systemName: f.symbol).font(.system(size: 18)).foregroundColor(f.tint).frame(width: 26)
                                            VStack(alignment: .leading, spacing: 2) { Text(f.title).font(.system(size: 12.5, weight: .heavy, design: .rounded)).foregroundColor(Theme.text); Text(f.about).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(Theme.dim).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                                            Spacer(minLength: 0)
                                        }.padding(10).frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading).background(tile(q.form == f, f.tint)).contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                }
                            }
                            if q.form == .one {
                                HStack(spacing: 8) { Text("They meet in a").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(Theme.dim)
                                    ForEach(FaithHouse.allCases) { h in Button { q.house = h } label: { Text(h.title).font(.system(size: 11.5, weight: .bold, design: .rounded)).foregroundColor(q.house == h ? Theme.text : Theme.dim).padding(.horizontal, 14).padding(.vertical, 6).background(tile(q.house == h, Theme.cyan)).contentShape(Rectangle()) }.buttonStyle(.plain) } }
                            }
                            head("NAME")
                            HStack(spacing: 8) {
                                TextField("Name of the religion", text: Binding(get: { q.name }, set: { if $0 != q.name { q.name = $0; q.named = true } })).textFieldStyle(.plain).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundColor(Theme.text).padding(.horizontal, 10).padding(.vertical, 7).background(tile(false, Theme.cyan))
                                Button { q.name = Self.suggest(q.form); q.named = false } label: { Label("Another name", systemImage: "dice").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan).padding(.horizontal, 11).padding(.vertical, 8).background(tile(false, Theme.cyan)).contentShape(Rectangle()) }.buttonStyle(.plain)
                            }
                        }
                        head("TEACHINGS")
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 215), spacing: 7)], spacing: 7) {
                            ForEach(FaithTeaching.allCases) { t in let on = q.teachings.contains(t)
                                Button { if on { q.teachings.removeAll { $0 == t } } else { q.teachings.append(t) } } label: {
                                    HStack(alignment: .top, spacing: 7) {
                                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 12)).foregroundColor(on ? q.form.tint : Theme.faint)
                                        VStack(alignment: .leading, spacing: 1) { Text(t.title).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.text); Text(t.about).font(.system(size: 9.4, weight: .medium, design: .rounded)).foregroundColor(Theme.dim).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                                        Spacer(minLength: 0)
                                    }.padding(8).frame(maxWidth: .infinity, minHeight: 53, alignment: .topLeading).background(tile(on, q.form.tint)).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }
                        head("IN YOUR OWN WORDS")
                        ForEach(q.sayings.indices, id: \.self) { i in HStack(spacing: 7) { Text("“\(q.sayings[i])”").font(.system(size: 11.5, weight: .semibold, design: .rounded)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 4); Button { q.sayings.remove(at: i) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundColor(Theme.dim).frame(width: 20, height: 18).contentShape(Rectangle()) }.buttonStyle(.plain) }.padding(.horizontal, 10).padding(.vertical, 5).background(tile(true, q.form.tint)) }
                        if q.sayings.count < Self.most {
                            HStack(spacing: 8) {
                                TextField("A new idea, such as: whoever plants a tree lives twice", text: $q.word).textFieldStyle(.plain).font(.system(size: 12, weight: .medium, design: .rounded)).foregroundColor(Theme.text).onSubmit(add).padding(.horizontal, 10).padding(.vertical, 7).background(tile(false, Theme.cyan))
                                Button(action: add) { Text("Add").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan).padding(.horizontal, 14).padding(.vertical, 8).background(tile(false, Theme.cyan)).contentShape(Rectangle()) }.buttonStyle(.plain)
                            }
                        }
                    }.padding(.trailing, 10)
                } }
                HStack {
                    Text("In this age they gather at \(CityFaithCard.a(FaithPlace.name(q.form, q.house, era: era))).").font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.dim)
                    Spacer()
                    if q.choosing { Button { q.choosing = false } label: { Text("Back").font(.system(size: 12.5, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan).padding(.horizontal, 16).padding(.vertical, 8).contentShape(Rectangle()) }.buttonStyle(.plain) }
                    else { Button { add(); if existing == nil { q.choosing = true } else { finish() } } label: { Text(existing == nil ? "Choose the saint of \(clean)" : "Teach this").font(.system(size: 12.5, weight: .heavy, design: .rounded)).foregroundColor(.black).lineLimit(1).padding(.horizontal, 18).padding(.vertical, 8).background(Capsule().fill(Theme.cyan)).contentShape(Capsule()) }.buttonStyle(.plain).disabled(clean.isEmpty).opacity(clean.isEmpty ? 0.4 : 1) }
                }
            }
            .padding(16).frame(maxWidth: 800, maxHeight: 690)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0.06, green: 0.075, blue: 0.115)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .padding(24)
        }
    }

    /// Dev tool: the card and one of the windows, drawn to a file without showing anything.
    static func picture(to path: String, show: String) {
        var r = SplitMix64(seed: 5); var a = FaithHistory.make(.one, biome: .temperateForest, city: "Here", day: 0, &r); let b = FaithHistory.make(.spirits, biome: .temperateForest, city: "Here", day: 0, &r), c0 = FaithHistory.make(.gods, biome: .temperateForest, city: "Here", day: 0, &r), year = 365.2425, now = 720 * year; a.sayings = ["Whoever plants a tree lives twice"]; a.byPlayer = true; a.bornDay = 610 * year
        var d = City(name: "Testford", cellIndex: 0, lat: 45, lon: 0, ownerIndex: 0, founderIndex: 0, isCapital: false, population: 4200, foundedDay: 0); let who = CityLeadership.saints(for: d, day: now, era: 5, biome: .temperateForest)
        func saint(_ k: Int, _ since: Double, _ died: Double?) -> Saint { var p = who[k]; p.bornDay = since - 31 * year; return Saint(person: p, since: since, city: d.id, place: d.name, arrived: since, visited: [UUID(), d.id], won: 640, died: died) }; a.saints = [saint(3, 612 * year, 641 * year), saint(0, 700 * year, nil)]
        func at(_ t: Double) -> [UUID: Double] { let y = t / year, g = 0.13 / (1 + exp(-(y - 260) / 55)), n = y < 610 ? 0 : 0.56 / (1 + exp(-(y - 668) / 14)); var o = [b.id: (1 - g) * (1 - n)]; if g > 0.003 { o[c0.id] = g * (1 - n) }; if n > 0 { o[a.id] = n }; return o }
        d.census = stride(from: 0.0, to: 720, by: 6).map { FaithCount(day: $0 * year, people: 60 * exp($0 / 170) * (1 - 0.3 * exp(-pow(($0 - 430) / 30, 2))), shares: at($0 * year)) }; d.faiths = at(now).map { FaithShare(faith: $0.key, share: $0.value, since: 0, housed: 0) }.sorted { $0.share > $1.share }
        var l = CityMapLayout.make(seed: 9, sizeClass: 2, foundingEra: 3, waterKind: 0, waterSide: 0, biome: .temperateForest, population: 900, mountains: [], terrainElevation: 0, terrainRuggedness: 0, farming: true, crops: [], markets: true); l.worship = [CityWorship(faith: a.id, name: a.name, form: .one, house: a.worship, teachings: a.teachings, share: 0.8, begun: -400)]; l.preacher = CityPreacher(name: a.saint!.name, female: a.saint!.person.female, worship: l.worship[0])
        let designer = FaithDesigner(city: d, existing: show == "teach" ? a : nil, biome: .temperateForest, era: 5, people: who, day: now, picking: show == "saint", done: { _, _ in }, close: {})
        let record = FaithRecord(city: d, cities: [d], faiths: [a, b, c0], day: now, canonize: { _ in }, close: {}, hover: show == "hover" ? 104 : nil, table: show == "table")
        let v = HStack(spacing: 0) { VStack { CityFaithCard(city: d, faiths: [a, b, c0], layout: l, snapshot: .sample(population: 900, development: 5.5), day: now, introduce: {}, teach: { _ in }, record: {}, canonize: { _ in }); Spacer() }.padding(10).frame(width: 290); if ["record", "hover", "table"].contains(show) { record } else { designer } }.frame(width: 1140, height: 740).background(Color(red: 0.045, green: 0.055, blue: 0.085)).preferredColorScheme(.dark)
        let h = NSHostingView(rootView: v); h.frame = NSRect(x: 0, y: 0, width: 1140, height: 740); let w = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = h; w.appearance = NSAppearance(named: .darkAqua); h.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.8))
        if let m = h.bitmapImageRepForCachingDisplay(in: h.bounds) { h.cacheDisplay(in: h.bounds, to: m); try? m.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path)) }
    }
}
