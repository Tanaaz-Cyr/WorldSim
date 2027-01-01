import AVFoundation
import AppKit
import simd

/// What people say. Every city has a tongue of its own, made up from its seed: the sounds it likes, how its words are built and
/// the tune of its sentences. The Mac's own voices read it, so it has the life of speech without meaning anything in any language.
final class CityTongue {
    enum Manner: Int { case chat, lecture, hawk, child, prayer, order }
    struct Speaker { var key: UInt64, female: Bool, child: Bool, elder: Bool }

    static let shared = CityTongue()
    private let lock = NSLock(), queue = DispatchQueue(label: "worldsim.sound.speech", qos: .utility)
    private var seed: UInt64 = 0, words: [String] = [], voices: [(AVSpeechSynthesisVoice, Bool)] = []
    private struct Line { var sound: AVAudioPCMBuffer; var told = 0 }
    private var ready: [String: [Line]] = [:], asked: [String: Int] = [:], busy = 0
    /// Voices that read a made-up word as it is written.
    private static let plain = ["it", "es", "fi", "tr", "id", "hr", "cs", "pl", "hu", "ro", "sk", "nl", "sv", "pt", "el", "ms", "ca", "nb", "da"]

    /// Settles on the language of a city.
    func speak(of s: UInt64) {
        lock.lock(); let fresh = s != seed || words.isEmpty; lock.unlock(); guard fresh else { return }
        var r = SplitMix64(seed: s ^ 0x544F_4E47_5545); func pick<T>(_ a: [T]) -> T { a[Int(r.next() % UInt64(a.count))] }
        let soft = ["m", "n", "l", "v", "r", "y", "s", "z"], hard = ["k", "t", "b", "d", "g", "p"], pairs = ["tr", "dr", "kr", "br", "zl", "vr", "gr", "kl", "sm", "st", "sk", "pl", "gl", "mn", "ts"]
        let on = (0..<5).map { _ in pick(soft) } + (0..<4).map { _ in pick(hard) } + (0..<3).map { _ in pick(pairs) }, mid = ["a", "e", "i", "o", "u", "a", "o"].filter { _ in r.nextFloat() > 0.22 } + ["a"], end = (0..<3).map { _ in pick(["n", "r", "l", "s", "k", "m", "sh", "t"]) }, open = 0.45 + 0.4 * r.nextFloat()
        var list: [String] = []; let check = NSSpellChecker.shared, known = Set(check.availableLanguages), real = (["en"] + Self.plain.filter(known.contains).prefix(8)).filter { spells("xqzvkj", $0) == false }.prefix(6)      // dictionaries that know a wrong word when they see one
        func spells(_ w: String, _ l: String) -> Bool { check.checkSpelling(of: w, startingAt: 0, language: l, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound }
        for k in 0..<150 {
            let n = k < 30 ? 1 : 2 + Int(r.next() % 3); var w = ""; for i in 0..<n { w += i > 0 && r.nextFloat() < 0.15 ? "" : pick(on); w += pick(mid); if r.nextFloat() > open, i == n - 1 || r.nextFloat() < 0.5 { w += pick(end) } }
            if w.count < 3 || list.contains(w) || real.contains(where: { spells(w, $0) }) { continue }; list.append(w)      // nothing that is a word anywhere
        }
        let all = AVSpeechSynthesisVoice.speechVoices().filter { v in !v.voiceTraits.contains(.isNoveltyVoice) && !v.voiceTraits.contains(.isPersonalVoice) && v.identifier.hasPrefix("com.apple.voice.") && (Self.plain.contains(String(v.language.prefix(2))) || v.gender == .male && ["en", "fr"].contains(String(v.language.prefix(2)))) }      // few men read anything but these
        var own: [(AVSpeechSynthesisVoice, Bool)] = []; for female in [true, false] { var a = all.filter { ($0.gender == .female) == female }.sorted { $0.identifier < $1.identifier }; for _ in 0..<min(3, a.count) { let i = Int(r.next() % UInt64(a.count)); own.append((a.remove(at: i), female)) } }
        lock.lock(); seed = s; words = list; voices = own; ready = [:]; asked = [:]; lock.unlock()
    }

    private func line(_ m: Manner, _ r: inout SplitMix64, _ w: [String]) -> String {
        func word() -> String { w[Int(r.next() % UInt64(w.count))] }; func clause(_ a: Int, _ b: Int) -> String { (0..<(a + Int(r.next() % UInt64(b - a + 1)))).map { _ in word() }.joined(separator: " ") }
        switch m {
        case .chat: let n = 1 + Int(r.next() % 3); return (0..<n).map { _ in clause(2, 7) + [".", ".", "?", "!", ", " + clause(1, 4) + "."][Int(r.next() % 5)] }.joined(separator: " ")
        case .lecture: return clause(3, 6) + ", " + clause(4, 8) + ". " + (r.nextFloat() < 0.6 ? clause(1, 2) + "... " + clause(4, 9) + ", " + clause(2, 5) + "." : clause(5, 9) + "?")      // a thought, a pause, and on
        case .hawk: let a = word(); return "\(a), \(a)! " + clause(2, 4) + "!"
        case .child: return clause(1, 4) + ["!", "?", "!", "."][Int(r.next() % 4)]
        case .prayer: return clause(3, 5) + ", " + clause(3, 5) + ", " + clause(2, 4) + "."
        case .order: return clause(1, 3) + "!"
        }
    }

    /// Something for this person to say, or nil while it is being thought up.
    func says(_ p: Speaker, _ m: Manner, wait: Bool = false) -> AVAudioPCMBuffer? {
        lock.lock(); let w = words, v = voices.filter { $0.1 == (p.female || p.child) }, n = Int(p.key % 3), id = "\(m.rawValue)\(p.female)\(p.child)\(p.elder)\(n)"; guard w.count > 8, let voice = v.isEmpty ? nil : v[n % v.count].0 else { lock.unlock(); return nil }
        let have = ready[id] ?? [], count = asked[id] ?? 0, more = have.filter { $0.told == 0 }.count < 2 && busy < 3 && count - have.count < 2 && (have.count < 5 || have.contains { $0.told > 1 }); if more { asked[id] = count + 1; busy += 1 }
        var out: AVAudioPCMBuffer?; if let i = have.indices.min(by: { have[$0].told < have[$1].told }) { out = have[i].sound; ready[id]![i].told += 1 }; lock.unlock()
        if more {
            var r = SplitMix64(seed: p.key ^ UInt64(count) &* 0x9E37_79B9 ^ UInt64(m.rawValue) << 40); let u = AVSpeechUtterance(string: line(m, &r, w)); u.voice = voice; u.pitchMultiplier = (p.child ? 1.55 : p.elder ? 0.86 : 0.92 + 0.10 * Float(n)) * (m == .hawk ? 1.08 : 1); u.rate = AVSpeechUtteranceDefaultSpeechRate * (m == .lecture ? 0.90 : m == .prayer ? 0.72 : p.elder ? 0.86 : 1.0 + 0.05 * Float(n))
            let done = { [self] (b: AVAudioPCMBuffer?) in lock.lock(); busy -= 1; if let b { var l = ready[id] ?? []; if l.count >= 5, let i = l.indices.max(by: { l[$0].told < l[$1].told }) { l.remove(at: i) }; l.append(Line(sound: b)); ready[id] = l }; lock.unlock() }
            if wait { done(Self.read(u)); return out ?? says(p, m) } else { queue.async { done(Self.read(u)) } }
        }
        return out
    }

    /// Dev tool: a few lines of a city's language, and who reads them.
    func sample(_ s: UInt64, to folder: String) -> String {
        speak(of: s); var out = "dictionaries \(NSSpellChecker.shared.availableLanguages)\nwords \(words.count): \(words.prefix(14).joined(separator: " "))\nvoices \(voices.map { "\($0.0.name) \($0.0.language) \($0.1 ? "f" : "m")" })\n"
        for (i, (m, f, c, e)) in [(Manner.lecture, false, false, true), (.lecture, true, false, false), (.chat, false, false, false), (.chat, true, false, false), (.child, false, true, false), (.hawk, false, false, false)].enumerated() {
            let t = CACurrentMediaTime(), b = says(.init(key: UInt64(i * 7 + 1), female: f, child: c, elder: e), m, wait: true); out += "\(m) \(b.map { String(format: "%.1f s", Double($0.frameLength) / SoundEngine.rate) } ?? "nothing") in \(String(format: "%.2f", CACurrentMediaTime() - t))\n"
            if let b, let f = try? AVAudioFile(forWriting: URL(fileURLWithPath: "\(folder)/voice\(i).wav"), settings: b.format.settings) { try? f.write(from: b) } }
        return out
    }
    /// Has the voice read to a buffer, never aloud, brought to the engine's rate and an even level.
    private static func read(_ u: AVSpeechUtterance) -> AVAudioPCMBuffer? {
        let synth = AVSpeechSynthesizer(), end = DispatchSemaphore(value: 0), lock = NSLock(); var all: [Float] = [], rate = 22_050.0, over = false
        synth.write(u) { b in
            lock.lock(); defer { lock.unlock() }; guard !over, let p = b as? AVAudioPCMBuffer else { return }; if p.frameLength == 0 { over = true; end.signal(); return }; rate = p.format.sampleRate; let n = Int(p.frameLength)
            if let f = p.floatChannelData { all += UnsafeBufferPointer(start: f[0], count: n) } else if let f = p.int16ChannelData { all += UnsafeBufferPointer(start: f[0], count: n).map { Float($0) / 32768 } } else if let f = p.int32ChannelData { all += UnsafeBufferPointer(start: f[0], count: n).map { Float($0) / 2_147_483_648 } }
        }
        let limit = Date(timeIntervalSinceNow: 8); if Thread.isMainThread { while end.wait(timeout: .now()) != .success, Date() < limit { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) } } else { _ = end.wait(timeout: .now() + 8) }
        lock.lock(); over = true; let x = all; lock.unlock(); guard let a = x.firstIndex(where: { abs($0) > 0.01 }), let z = x.lastIndex(where: { abs($0) > 0.01 }), z - a > 2000 else { return nil }
        let k = rate / SoundEngine.rate, n = Int(Double(z - a) / k); guard let f = AVAudioFormat(standardFormatWithSampleRate: SoundEngine.rate, channels: 1), let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(n)) else { return nil }; b.frameLength = AVAudioFrameCount(n); let o = b.floatChannelData![0]; var sum: Float = 0, loud = 0
        for i in 0..<n { let q = Double(a) + Double(i) * k, j = Int(q), t = Float(q - Double(j)), v = x[j] + (x[min(j + 1, x.count - 1)] - x[j]) * t; o[i] = v; if abs(v) > 0.02 { sum += v * v; loud += 1 } }
        let g = min(6, 0.15 / max(0.005, sqrtf(sum / Float(max(loud, 1))))); for i in 0..<n { let v = o[i] * g; o[i] = abs(v) < 0.8 ? v : copysignf(0.8 + 0.18 * tanhf((abs(v) - 0.8) / 0.18), v) }
        return b
    }
}
