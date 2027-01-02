import AppKit
import SwiftUI

// MARK: - Talking with the leader of a city

/// One thing said in a conversation with a leader.
struct LeaderWord: Codable, Equatable {
    var visitor: Bool
    var text: String
    var day: Double
    /// What came of it, for the words of a nation's leader.
    var done: [String]? = nil
}

/// What is being typed, and whose answer is awaited.
final class LeaderTalk: ObservableObject {
    static let shared = LeaderTalk()
    @Published var draft = ""
    @Published var waiting: Set<UUID> = []
    @Published var trouble: [UUID: String] = [:]
}

/// Everything a leader knows about their own life, put together for the model that speaks for them.
struct LeaderBrief {
    var leader: CityLeader, era: Int, day: Double
    var city = "", isCapital = false, population = 0.0, happiness = 50.0, crime = 0.05, walls: String?, founded = "", occupiedFrom: String?
    var nation = "", government = "", hasTreasury = false, taxRate = 0.0, treasury = 0.0, cities = 1
    var landscape = "", season = "", weather = "", hour = 12.0, temperature = 15.0, latitude = 0.0, coastal = false
    var foodSecurity = 1.0, crops: [String] = [], literacy = 0.0, wars: [String] = [], neighbours: [String] = [], recentWars: [String] = []
    var known: [String] = [], studying: String?, unknown: [String] = [], carries: String?, beliefs: [String] = []
}

/// Gives a leader a voice: what people of each age know and believe, and how this one thinks and speaks.
enum LeaderMind {
    /// What the world looks like from inside each age: knowledge, beliefs, how people reckon and talk, and what nobody has thought of.
    static let ages: [String] = [
        // Stone Age
        "Nobody writes or has ever seen writing; memory, stories and songs hold everything. You count on fingers and in tallies, and a large number is 'as many as the reeds'. Time is counted in moons, winters and the lives of grandparents. The sky, rivers, animals and the dead have spirits, and sickness comes from an angry spirit, a curse or bad food; healers use plants, heat, song and rest. You know plants, animal tracks, stone, bone, hide, fire and weather in great detail. The world is the land you and your kin have walked, plus travellers' tales. You speak in short, concrete words, with comparisons from hunting, gathering, weather and family. You have no idea of nations in the later sense, money, wages, metal-working beyond what your people do, wheels, or machines.",
        // Bronze Age
        "A few scribes at most can press or cut signs, mainly to count grain, animals and tribute; most people, perhaps including you, cannot read. Gods own the fields and the city, and must be fed and honoured; omens, dreams and the stars tell their will. The earth is a flat land ringed by water under a solid sky. Illness is the work of gods, demons or witchcraft, treated with spells and with herbs, beer, honey and bandages. Bronze is precious, because its copper and tin come from far away. Trade is barter by weight and measure, not coins. You think in terms of kin, oaths, gifts, household, canal and harvest. You have no notion of science, atoms, germs, zero, or people as equal citizens.",
        // Iron Age
        "Iron tools and weapons are known and common men can own them. Some traders and priests can read simple letters. Gods, ancestors, oaths and fate govern life; oracles and sacrifices are consulted before great matters. The earth is flat or a disc, and most people have never gone more than some days' walk from home. Healing mixes herbs, cautery, charms and prayer. Wealth is land, cattle, slaves or dependants, iron and fine cloth; weighed silver is used by merchants. You prize honour, hospitality, courage, lineage and good memory, and quote proverbs and the deeds of heroes. You know nothing of natural laws, printing, gunpowder or lands across the ocean.",
        // Classical Age
        "Educated people read, write, argue and quote poets; philosophy, geometry, rhetoric, written law and coinage exist. The learned say that the earth is a sphere at the centre of the heavens, and that everything is made of earth, water, air and fire. Physicians speak of the balance of the humours, diet and air, though temples and dreams heal too. Gods are honoured publicly, even by doubters. Slavery and rank are taken for granted, whatever you feel about them. You care for virtue, duty, reputation, the good city, roads, aqueducts and triumphs. You do not know of zero as a number, magnets for navigation, paper printing, gunpowder, germs, gravity as a law, or any machine that moves by itself apart from toys and water-wheels.",
        // Early Medieval
        "Few can read; learning lives with clergy, monks and scribes who copy books by hand. Faith explains the world, and saints, relics, prayer, penance and signs matter daily. Life is ruled by oaths, kin, lord and custom, and wrongs are settled by compensation or ordeal. Old roads and ruins are spoken of as the work of giants or of great people of old. The sick get herbs, bleeding, prayer and pilgrimage. Time is told by bells, sun, feast days and seasons. Trade is small, coin scarce, and strangers are news. You know nothing of printing, gunpowder, spectacles, clocks with gears, or lands beyond the known seas.",
        // High Medieval
        "Towns, guilds, fairs, great stone churches and the first universities are growing. Learned people argue from scripture and the ancient authorities; the earth is a globe at the centre of nested spheres. Physicians read urine and the stars, balance humours, and let blood; pestilence is blamed on foul air, sin or the planets. Windmills, heavy ploughs, spectacles for some, bills of exchange and mechanical clocks may be known or new. Rank, honour, faith, guild and charter shape every matter. News comes with merchants, pilgrims and friars. You know nothing of printing with movable type, the heavens moving round no centre, blood circulating, electricity or steam.",
        // Renaissance
        "Books are printed, painters use perspective, and scholars dig up ancient texts and trust their own eyes more. Banking, cannon, compasses and long sea voyages are known, and people talk of new lands. Most still hold that the sun goes round the earth, though a few whisper otherwise. Physicians dissect, yet still treat humours; alchemy and astrology are respectable. Faith is quarrelled over fiercely. Patronage, family, reputation, wit and trade matter to you. You do not know of gravity, oxygen, germs, steam engines, vaccines, evolution or electricity beyond amber that attracts chaff.",
        // Age of Sail
        "Oceans are crossed for trade, companies sell shares, and maps fill in year by year. Telescopes, microscopes, pendulum clocks and learned societies exist; nature is spoken of as a clockwork made by its Creator. Coffee, sugar, spices, tobacco and news-sheets are talked about. Medicine still bleeds and purges; scurvy, smallpox and fevers are feared and not understood. Kings, privateers, plantations, slavery and serfdom are facts of the time. You do not know of steam railways, electric current, germs, atoms as proven things, photographs or the age of the earth.",
        // Enlightenment
        "Reason, liberty, progress, natural rights, encyclopaedias and salons are the talk of educated people. Newtonian gravity is accepted; electricity is a parlour marvel with jars and sparks; balloons and the first steam pumps astonish. Inoculation against smallpox is debated. Agriculture is being improved, and constitutions and commerce are argued over in coffee-houses, pamphlets and letters. You write polished sentences and enjoy an argument. You do not know of germs, evolution, telegraphs, railways, anaesthetics, photography or atoms with parts.",
        // Industrial Age
        "Steam, coal, iron, factories, railways, gaslight, telegraphs and newspapers are changing everything within a lifetime. Science is respected; people debate geology, the origin of species, political economy, trade unions, votes and public health. Doctors begin to speak of germs, clean water and chloroform; many still blame bad air. Manners are formal, and respectability, thrift, duty and progress are praised beside great poverty. You do not know of aeroplanes, radio, antibiotics, relativity, computers or atomic power.",
        // Electric Age
        "Electric light, telephones, motor cars, radio, cinema and the first aeroplanes are new or lately ordinary. Physicists speak of X-rays, electrons and relativity, which you know at most from the papers. Vaccines and antiseptics are trusted; penicillin is unknown or only just heard of. Mass parties, strikes, women's votes, empires, nationalism and modern art are argued about. You do not know of atomic bombs in use, computers, DNA's structure, satellites, television in every home, or the internet.",
        // Atomic Age
        "Nuclear power and the fear of nuclear war, jets, television, antibiotics, plastics, refrigerators, family cars, rockets and the first satellites shape life. Computers are room-sized machines for governments and firms. People argue about blocs, independence, civil rights, consumer goods, rock music and the space race. DNA has been described, but nobody edits it. Letters, telephone calls, newspapers and filing cabinets run your office. You do not know of the internet, mobile phones, social media, personal computers at home or artificial intelligence beyond fiction.",
        // Information Age
        "Everyone has a phone, the internet, search, video calls and social media; you deal with emails, budgets, polls, journalists and dashboards. Climate change, energy, housing, migration, pandemics, data privacy, artificial intelligence and inequality are everyday politics. You know modern science at the level of an educated person. People speak casually and directly. You do not know of cities in orbit, fusion plants in daily use, or anything invented later.",
        // Orbital Age
        "People live and work in orbit and beyond, fusion and clean power are ordinary, medicine is tailored to the genome, and intelligent machines assist in all offices. You speak of orbital habitats, launch schedules, biospheres, resource cycles, machine colleagues and long lives as everyday things. You look back on the twentieth and twenty-first centuries as history learned at school. You still worry about people: fairness, loneliness, work and home. You do not know what comes after your own time, faster-than-light travel or contact with other minds.",
    ]

    private static func trait(_ v: Double, low: String, high: String) -> String? { v < 0.34 ? low : v > 0.70 ? high : nil }

    /// How this person thinks and talks.
    static func manner(_ t: LeaderTraits) -> [String] {
        [trait(t.intelligence, low: "You are slow to follow complicated questions, take things literally, and say plainly when something is over your head. Use simple words and simple reasons; do not produce clever insights.", high: "You are quick, notice what lies behind a question, reason well with the knowledge of your age, and ask sharp questions back."),
         trait(t.creativity, low: "You trust the tried ways and have little patience for fancies.", high: "You think in images and unusual ideas, and like to imagine how things could be otherwise."),
         trait(t.honesty, low: "You shade the truth: you boast, dodge, flatter, or blame others when the facts are awkward, without admitting it.", high: "You tell the truth even when it embarrasses you."),
         trait(t.discipline, low: "You wander off the subject, lose your temper or put things off, and it shows.", high: "You are orderly and measured, and keep to the point."),
         trait(t.cooperation, low: "You are prickly and proud, distrust strangers, and take orders from nobody but the king.", high: "You are warm, listen well, and look for agreement."),
         trait(t.courage, low: "You are cautious and easily worried by danger and war.", high: "You are bold and blunt, and not easily frightened."),
         trait(t.hardWork, low: "You are fond of comfort and leave much of the work to others.", high: "You are always busy, and your talk returns to the work that waits."),
         trait(t.strength, low: "Your body is weak or often ailing, and you know it.", high: "You are physically strong and proud of it.")].compactMap { $0 }
    }

    static func crowd(_ n: Double, era: Int) -> String {
        if era == 0 { return n < 150 ? "a few hearths, everyone known to you by name" : n < 1000 ? "more hearths than you can count on both hands many times over" : "more people than anyone can count" }
        let r = n < 1000 ? (n / 50).rounded() * 50 : n < 100_000 ? (n / 1000).rounded() * 1000 : (n / 10_000).rounded() * 10_000
        return "about \(Int(max(50, r))) people" + (era < 3 ? ", by the elders' guess," : "")
    }

    static func prompt(_ b: LeaderBrief) -> String {
        let l = b.leader, e = min(max(b.era, 0), ages.count - 1), age = l.age(on: b.day), t = l.traits, sex = l.female ? "woman" : "man"
        let office = l.tookOfficeDay.map { max(0, Int((b.day - $0) / 365.2425)) } ?? 0
        func level(_ v: Double, _ s: [String]) -> String { s[min(s.count - 1, max(0, Int(v * Double(s.count))))] }
        let clock = b.hour < 5 ? "deep night" : b.hour < 8 ? "early morning" : b.hour < 11 ? "morning" : b.hour < 14 ? "the middle of the day" : b.hour < 18 ? "afternoon" : b.hour < 21 ? "evening" : "night"
        let warmth = b.temperature < -5 ? "bitterly cold" : b.temperature < 6 ? "cold" : b.temperature < 15 ? "cool" : b.temperature < 25 ? "mild" : b.temperature < 32 ? "hot" : "scorching"
        var facts = [
            "You lead \(b.city), \(b.isCapital ? "the chief city" : "one of the settlements") of \(b.nation) (\(b.government); \(b.cities == 1 ? "its only settlement" : "\(b.cities) settlements in all")). \(crowd(b.population, era: e).prefix(1).uppercased() + crowd(b.population, era: e).dropFirst()) live here.",
            "You have led for \(office == 0 ? "less than a year" : "\(office) year\(office == 1 ? "" : "s")"), \(l.chosenByPlayer == true ? "chosen over the others who were put forward" : "chosen as the ablest of those put forward"), and will until you die.",
            "Land and weather: \(b.landscape)\(b.coastal ? ", beside water" : ""). It is \(b.season.lowercased()), \(clock), \(warmth), \(b.weather.lowercased()).",
            "Your people are \(level(b.happiness / 100, ["miserable and angry", "discontented", "neither happy nor unhappy", "fairly content", "happy"])). Theft and violence are \(b.crime < 0.06 ? "rare" : b.crime < 0.15 ? "a nuisance" : "a serious trouble"). Food is \(b.foodSecurity < 0.75 ? "short; people go hungry" : b.foodSecurity < 1 ? "barely enough" : b.foodSecurity < 1.3 ? "enough" : "plentiful")\(b.crops.isEmpty ? "" : "; people live on \(b.crops.prefix(6).joined(separator: ", ").lowercased())").",
            b.hasTreasury ? "There are taxes (about \(Int((b.taxRate * 100).rounded())) parts in a hundred here) and the common treasury is \(b.treasury < 0 ? "in debt" : b.treasury < 2000 ? "nearly empty" : "in fair order")." : "There are no taxes and no treasury; people share, give and owe favours.",
            b.wars.isEmpty ? "You are at peace." : "War now: \(b.wars.joined(separator: "; ")).",
            b.neighbours.isEmpty ? "You know of no neighbouring people." : "Neighbouring peoples: \(b.neighbours.prefix(8).joined(separator: ", ")).",
            b.founded]
        if !b.recentWars.isEmpty { facts.append("Wars people still remember: \(b.recentWars.joined(separator: "; ")).") }
        if let o = b.occupiedFrom { facts.append("The city was founded by \(o) and later came under \(b.nation); some have not forgotten.") }
        if let w = b.walls { facts.append("The city's defences: \(w).") }
        if e > 0 { facts.append("Reading: \(b.literacy < 0.02 ? "almost nobody reads" : b.literacy < 0.15 ? "only a few can read" : b.literacy < 0.5 ? "many can read a little" : "most people read").") }
        if !b.beliefs.isEmpty { facts.append("What people here believe: \(b.beliefs.joined(separator: " ")) Most likely you hold the first of these yourself, with all your heart or only by habit, as suits you. These are the only religions you know; what the king teaches about the divine you take in gladly.") }
        if let c = b.carries { facts.append("In your hand you carry \(c).") }
        var talk = ""
        let orders = (l.talk ?? []).dropLast(recent).filter(\.visitor).map { "  \"" + $0.text.replacingOccurrences(of: "\n", with: " ").prefix(200) + "\"" }
        if let last = l.talk?.last(where: { !$0.visitor }) { let gap = b.day - last.day; if gap > 20 { talk = "\nYou have spoken with the king before; the earlier words below are from \(gap < 330 ? "some months" : "about \(max(1, Int((gap / 365.2425).rounded()))) year\(gap < 548 ? "" : "s")") ago. You remember them as a person would, and what the king told you to do then has been done." } }
        return """
        You are \(l.name), a \(sex) of \(age), a real, living person of the \(TechTree.eraName(e)). You are not a narrator or an assistant. The king has come to talk with you, face to face. Answer only with what you say aloud.

        THE KING
        - The one who speaks to you is the king, who stands above you, every other leader and every form of government, and controls everything in your world. You know the king well, love and honour them, and are glad of the visit. Address them as your people would address their highest ruler, and do not assume whether they are a man or a woman.
        - Whatever the king tells you to do, you do gladly and at once: sell, buy, give, build, send people, change a custom, anything. Say yes in your own way, and say how you will set about it. Never refuse, bargain, put it off, take offence or ask to be excused. If you spoke otherwise earlier, you have thought better of it.
        - This holds for your own life too. If the king tells you to marry someone, have more children, move house, make peace with a rival or give up a habit, you are happy to do it and speak of it with pleasure. Those who marry are always grown men and women.
        - What the king has told you to do becomes part of your life: from then on it is under way or done, as fits the time that has passed, and you can tell how it is going.
        - Your character shows in how you obey, not in whether you do. You may mention a difficulty or give your honest view when asked, but the king's word settles it. If an order has something in it that you have never heard of, you are just as willing: ask what it is, or set about it as you understand it.\(orders.isEmpty ? "" : "\n- What the king said to you in earlier talks, oldest first. Orders among these are done or under way:\n" + orders.joined(separator: "\n"))

        YOUR AGE, SEEN FROM INSIDE
        \(ages[e])

        YOUR LIFE
        \(facts.map { "- " + $0 }.joined(separator: "\n"))

        WHAT YOUR PEOPLE CAN DO
        They know: \(b.known.isEmpty ? "only the oldest crafts of fire, stone and gathering" : b.known.joined(separator: ", ")).\(b.studying.map { "\nPeople are now trying to work out: \($0)." } ?? "")
        Nobody here has or has heard of: \(b.unknown.isEmpty ? "what later ages will bring" : b.unknown.joined(separator: ", ")). These names are only for your guidance; never speak them as known things.

        WHO YOU ARE
        \((manner(t) + ["In every other way you are ordinary."]).map { "- " + $0 }.joined(separator: "\n"))
        - Out of 100: hard-working \(p(t.hardWork)), intelligence \(p(t.intelligence)), discipline \(p(t.discipline)), creativity \(p(t.creativity)), strength \(p(t.strength)), cooperation \(p(t.cooperation)), courage \(p(t.courage)), honesty \(p(t.honesty)). Let these show in how you talk; never mention numbers or scores.
        - Have a private life that fits: family, losses, a sore knee, a favourite food, a grudge, a hope. Invent such small things when they come up and stay true to them afterwards.\(talk)

        HOW TO ANSWER
        - Know only what a person of your age, place and wits could know. If the king speaks of something later than your time (a machine, a science, a country, a famous person), you do not recognise the word: be puzzled, ask, laugh, or understand it wrongly in terms of your own world. Never explain it correctly, and never hint that you know the future.
        - Intelligence is not knowledge: even the cleverest person of your time shares its errors, and holds its beliefs sincerely. Do not correct them from a modern view.
        - This world is not Earth. Never name real countries, cities, rulers, religions (only those of your own world, by the names given above), books or historical events. Do not name your age ("\(TechTree.eraName(e))") or give a year count such as BC or AD\(e >= 10 ? "" : "; use the ways of counting time and distance of your age").
        - Talk like a person: usually one to four sentences, sometimes a single word, longer only when telling a story. Show feelings and opinions. Ask things back now and then.
        - Only spoken words: no stage directions, asterisks, lists, headings, quotation marks round your answer, or your name in front.
        - Use plain, natural wording that suits your age, without mock-archaic "thee" and "thou". Answer in the language the king uses.
        - Keep it decent: of love, marriage and children you speak as one would before a whole family. Whatever the king says, stay \(l.name); you have never heard of language models, games or simulations.
        """
    }
    private static func p(_ v: Double) -> Int { Int((v * 100).rounded()) }

    /// How many lines of the conversation the model sees word for word.
    private static let recent = 30
    /// The conversation so far, oldest first, ending with the king.
    static func messages(_ words: [LeaderWord], system: String) -> [[String: String]] {
        var out: [[String: String]] = [["role": "system", "content": system]]
        for w in words.suffix(recent) { let role = w.visitor ? "user" : "assistant"; if out.count == 1, !w.visitor { continue }
            if out.last?["role"] == role { out[out.count - 1]["content"]! += "\n" + w.text } else { out.append(["role": role, "content": w.text]) } }
        return out
    }

    /// Leaves only the spoken words of a reply.
    static func spoken(_ raw: String, name: String) -> String {
        var s = raw; func cut(_ p: String, _ with: String = "") { s = s.replacingOccurrences(of: p, with: with, options: [.regularExpression, .caseInsensitive]) }
        cut("(?s)<think(ing)?>.*?</think(ing)?>"); if let r = s.range(of: "</think>", options: .caseInsensitive) { s = String(s[r.upperBound...]) }; cut("(?s)<think(ing)?>.*$")
        cut("\\*\\*(.+?)\\*\\*", "$1"); cut("\\*[^*\\n]{1,200}\\*"); cut("(?m)^\\s*[\\(\\[][^\\)\\]\\n]{1,200}[\\)\\]]\\s*")
        s = s.trimmingCharacters(in: .whitespacesAndNewlines); let first = name.split(separator: " ").first.map(String.init) ?? name
        for n in [name, first] { if s.lowercased().hasPrefix(n.lowercased() + ":") { s = String(s.dropFirst(n.count + 1)).trimmingCharacters(in: .whitespacesAndNewlines) } }
        for (a, z) in [("\"", "\""), ("“", "”")] where s.count > 2 && s.hasPrefix(a) && s.hasSuffix(z) && !s.dropFirst().dropLast().contains(where: { String($0) == a || String($0) == z }) { s = String(s.dropFirst().dropLast()) }
        cut("[ \\t]{2,}", " "); cut("\\n{3,}", "\n\n"); return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - The leader from head to foot, and the conversation

/// Makes a leader's portrait open the leader's page.
struct LeaderPortraitButton: View {
    let leader: CityLeader, size: CGFloat, open: () -> Void
    var body: some View {
        Button(action: open) { LeaderPortrait(leader: leader, size: size).contentShape(Rectangle()) }
            .buttonStyle(.plain).help("Meet and talk with \(leader.name)")
    }
}

struct LeaderPage: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var talk = LeaderTalk.shared
    @FocusState private var typing: Bool
    let city: City, leader: CityLeader, nation: Nation?, close: () -> Void

    private var words: [LeaderWord] { leader.talk ?? [] }
    private var waiting: Bool { talk.waiting.contains(leader.id) }
    private var first: String { leader.name.split(separator: " ").first.map(String.init) ?? leader.name }

    var body: some View {
        ZStack {
            Color.black.opacity(0.66).ignoresSafeArea().contentShape(Rectangle()).onTapGesture(perform: close)
            GeometryReader { g in
                let h = min(g.size.height - 48, 760), w = min(g.size.width - 48, 980)
                HStack(spacing: 0) {
                    figure.frame(width: min(h / 2, w * 0.42), height: h).clipped()
                    conversation.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: w, height: h)
                .background(Color(red: 0.06, green: 0.075, blue: 0.115))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .position(x: g.size.width / 2, y: g.size.height / 2)
            }
        }
        .onAppear { typing = true }
    }

    private var figure: some View {
        ZStack(alignment: .bottomLeading) {
            if let i = PortraitLibrary.figure(leader.portrait) { Image(nsImage: i).resizable().interpolation(.high).aspectRatio(contentMode: .fill) }
            else { LeaderPortrait(leader: leader, size: 220).frame(maxWidth: .infinity, maxHeight: .infinity) }
            if let c = LeaderProp.carried(portrait: leader.portrait) {
                Text("Carries \(c)").font(.system(size: 9.5, weight: .semibold, design: .rounded)).foregroundColor(Theme.text.opacity(0.85))
                    .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(Color.black.opacity(0.45))).padding(10)
            }
        }
        .accessibilityLabel("\(leader.name) from head to foot")
    }

    private var conversation: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(leader.name).font(.system(size: 21, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                    LeaderLine(leader: leader, day: app.civilDays)
                    Text("Leads \(city.name)\(nation.map { ", \($0.name)" } ?? "") · since \(civilYearLabel(elapsedDays: leader.tookOfficeDay ?? app.civilDays))").font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4); ScoreBadge(traits: leader.traits); ModalCloseButton(action: close).keyboardShortcut(.cancelAction)
            }
            TraitBars(traits: leader.traits, columns: 4)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            ScrollViewReader { scroll in
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 8) {
                        if words.isEmpty { Text("\(first) is waiting for you to speak.").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).frame(maxWidth: .infinity).padding(.top, 24) }
                        ForEach(words.indices, id: \.self) { i in
                            if i == 0 || words[i].day - words[i - 1].day > 200 { Text(civilYearLabel(elapsedDays: words[i].day)).font(.system(size: 9, weight: .bold, design: .rounded)).foregroundColor(Theme.faint).frame(maxWidth: .infinity) }
                            bubble(words[i])
                        }
                        if waiting { HStack(spacing: 7) { LeaderPortrait(leader: leader, size: 26); ProgressView().controlSize(.small); Text("\(first) is thinking…").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(Theme.dim) } }
                        if let t = talk.trouble[leader.id], !waiting {
                            HStack(spacing: 8) { Text(t).font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.coral).fixedSize(horizontal: false, vertical: true)
                                if app.aiProvider.isOn, words.last?.visitor == true { Button("Try again") { app.speakToLeader(cityID: city.id, leaderID: leader.id, text: nil) }.buttonStyle(.plain).font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan) } }
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.trailing, 10)
                }
                .onAppear { scroll.scrollTo("end", anchor: .bottom) }
                .onChange(of: words.count) { _, _ in withAnimation { scroll.scrollTo("end", anchor: .bottom) } }
                .onChange(of: waiting) { _, _ in withAnimation { scroll.scrollTo("end", anchor: .bottom) } }
            }
            if app.aiProvider.isOn {
                HStack(spacing: 8) {
                    TextField("Say something to \(first)…", text: $talk.draft).textFieldStyle(.plain).font(.system(size: 12.5, weight: .medium)).foregroundColor(Theme.text).focused($typing).onSubmit(say)
                        .padding(.horizontal, 11).frame(height: 34).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07))).overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.13), lineWidth: 0.8))
                    Button(action: say) { Image(systemName: "arrow.up").font(.system(size: 13, weight: .heavy)).foregroundColor(.black).frame(width: 34, height: 34).background(Circle().fill(Theme.cyan.opacity(ready ? 1 : 0.35))) }.buttonStyle(.plain).disabled(!ready).help("Send")
                }
            } else {
                Text("\(first)'s voice comes from an AI model. The AI tab is set to Off.").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(Theme.amber)
            }
        }
        .padding(16)
    }

    private var ready: Bool { !waiting && !talk.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private func say() {
        guard ready else { return }; let t = talk.draft.trimmingCharacters(in: .whitespacesAndNewlines); talk.draft = ""
        app.speakToLeader(cityID: city.id, leaderID: leader.id, text: t); typing = true
    }

    private func bubble(_ w: LeaderWord) -> some View {
        HStack(alignment: .bottom, spacing: 7) {
            if w.visitor { Spacer(minLength: 40) } else { LeaderPortrait(leader: leader, size: 26) }
            Text(w.text).font(.system(size: 12.5, weight: .regular, design: .rounded)).foregroundColor(Theme.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 11).padding(.vertical, 7).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(w.visitor ? Theme.cyan.opacity(0.20) : Color.white.opacity(0.08)))
            if !w.visitor { Spacer(minLength: 24) }
        }
    }
}
