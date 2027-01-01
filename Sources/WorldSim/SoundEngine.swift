import AVFoundation
import simd

/// Plays everything that can be heard: loops that swell and fade with distance, and single sounds thrown into the scene.
///
/// Places are in metres. Whoever listens says once a frame where the ears are and which loops ought to be heard; the engine
/// does the rest on its own thread. When nobody has listened for a moment it falls silent and lets the sound hardware go.
final class SoundEngine {
    static let shared = SoundEngine()

    /// A loop that should be heard now. Without a place it is all around the listener.
    struct Bed {
        var id: String, sound: String, at: SIMD3<Float>?, gain: Float, rate: Float = 1
        /// Full strength within `near` metres, fading with distance beyond.
        var near: Float = 6, doppler = false, dull: Float = 0
    }
    /// A single sound. `near`: as for a loop; `late`: seconds until it starts; `part`: a given take instead of any.
    struct Shot { var sound: String, at: SIMD3<Float>, gain: Float, near: Float = 3, rate: Float = 1, late: Float = 0, dull: Float = 0, buffer: AVAudioPCMBuffer? = nil, voice: UInt64? = nil, pair = false }
    struct Ears {
        var at = SIMD3<Float>.zero, yaw: Float = 0
        /// How much of the world outside comes through: 1 in the open, less behind walls. Sounds of the room itself carry `voice`/`pair` untouched.
        var open: Float = 1, room = false
        /// Overview from high above: sounds carry further, as if the listener leaned in.
        var reach: Float = 1
    }

    static let rate = 32_000.0
    private let format = AVAudioFormat(standardFormatWithSampleRate: SoundEngine.rate, channels: 1)!
    private let queue = DispatchQueue(label: "worldsim.sound", qos: .userInteractive), loader = DispatchQueue(label: "worldsim.sound.load", qos: .utility)
    private let engine = AVAudioEngine(), air = AVAudioEnvironmentNode(), limiter = AVAudioUnitEffect(audioComponentDescription: .init(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter, componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))

    private final class Voice {
        let node = AVAudioPlayerNode(); var id = "", sound = "", at: SIMD3<Float>?, gain: Float = 0, now: Float = 0, near: Float = 6, rate: Float = 1, until = 0.0, side: Float = 0, dull: Float = 0, doppler = false, last: Float = 0, bend: Float = 1, wanted = false, loop = false, idle = true, born = 0.0, own = false, key: UInt64?
    }
    private var loops: [Voice] = [], singles: [Voice] = [], waiting: [(Double, Shot)] = []
    private var ears = Ears(), clock = 0.0, fade: Float = 0, heard = 0.0, running = false, built = false, hushed = false
    private let offline: Bool
    /// What the user has set.
    private var loud: Float = 0.8, on = true

    // MARK: The recordings

    private struct Entry: Decodable { var loop: Bool, parts: [[Int]] }
    private final class Clip { var parts: [AVAudioPCMBuffer] = [], used = 0.0, loop = false; var frames: Int { parts.reduce(0) { $0 + Int($1.frameLength) } } }
    private static let folder = CityMaterials.root.appendingPathComponent("Sounds")
    private static let index: [String: Entry] = (try? Data(contentsOf: folder.appendingPathComponent("index.json"))).flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    static var names: [String] { index.keys.sorted() }
    private var clips: [String: Clip] = [:], asked: Set<String> = [], turn: [String: Int] = [:]
    private var rng = SystemRandomNumberGenerator()

    private static func read(_ name: String) -> Clip? {
        guard let e = index[name], let f = try? AVAudioFile(forReading: folder.appendingPathComponent(name + ".caf")), f.length > 0, let all = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)), (try? f.read(into: all)) != nil, let src = all.floatChannelData?[0], f.processingFormat.sampleRate == rate else { return nil }
        let c = Clip(); c.loop = e.loop
        for p in e.parts where p.count == 2 && p[0] < Int(all.frameLength) { if let b = cut(src, p[0], min(p[1], Int(all.frameLength) - p[0]), all.format) { c.parts.append(b) } }
        return c.parts.isEmpty ? nil : c
    }
    private static func cut(_ s: UnsafePointer<Float>, _ a: Int, _ n: Int, _ f: AVAudioFormat) -> AVAudioPCMBuffer? { guard n > 0, let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(n)) else { return nil }; b.frameLength = AVAudioFrameCount(n); memcpy(b.floatChannelData![0], s + a, n * 4); return b }
    /// The recording if it is in memory; otherwise it is fetched for next time.
    private func clip(_ name: String) -> Clip? {
        if let c = clips[name] { c.used = clock; return c }; if offline { guard asked.insert(name).inserted, let c = Self.read(name) else { return nil }; clips[name] = c; return c }
        if asked.insert(name).inserted { loader.async { [weak self] in let c = Self.read(name); self?.queue.async { guard let self, let c else { return }; c.used = self.clock; self.clips[name] = c; self.trim() } } }
        return nil
    }
    /// Keeps the sounds in memory to about eight minutes.
    private func trim() {
        var total = clips.values.reduce(0) { $0 + $1.frames }; for (k, c) in clips.sorted(by: { $0.value.used < $1.value.used }) where total > Int(Self.rate) * 480 && clock - c.used > 20 { total -= c.frames; clips[k] = nil; asked.remove(k) }
    }

    // MARK: Setting up

    init(offline o: Bool = false) { offline = o }
    private func build() {
        built = true; engine.attach(air); engine.attach(limiter)
        for k in 0..<56 { let v = Voice(); v.loop = k < 22; engine.attach(v.node); engine.connect(v.node, to: air, format: format); v.node.renderingAlgorithm = v.loop ? .equalPowerPanning : .HRTF; v.node.sourceMode = .spatializeIfMono; v.loop ? loops.append(v) : singles.append(v) }
        air.distanceAttenuationParameters.distanceAttenuationModel = .inverse; air.distanceAttenuationParameters.rolloffFactor = 0; air.reverbParameters.enable = true; air.reverbParameters.loadFactoryReverbPreset(.mediumHall); air.reverbParameters.level = -6
        wire()
        if !offline { NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in self?.queue.async { guard let self, self.running else { return }; self.silence(); self.running = false; self.wire() } } }      // other headphones, another speaker
    }
    private func wire() {
        let hz = offline ? 44_100 : max(22_050, engine.outputNode.outputFormat(forBus: 0).sampleRate), two = AVAudioFormat(standardFormatWithSampleRate: hz, channels: 2)!
        engine.connect(air, to: limiter, format: two); engine.connect(limiter, to: engine.mainMixerNode, format: two)
    }
    private func silence() { for v in loops + singles { stop(v) }; waiting = [] }
    private func stop(_ v: Voice) { if !v.idle { v.node.stop() }; v.idle = true; v.id = ""; v.now = 0; v.gain = 0; v.wanted = false; v.until = 0; v.key = nil }

    // MARK: Listening

    /// Tells the engine where the ears are and what there is to hear. Called once a frame.
    func listen(_ e: Ears, beds: [Bed], shots: [Shot], volume: Float, dt: Float) {
        let now = CACurrentMediaTime(); queue.async { [self] in heard = now; on = volume > 0; loud = volume; take(e, beds, shots, now: now, dt: dt) }
    }
    private func take(_ e: Ears, _ beds: [Bed], _ shots: [Shot], now: Double, dt: Float) {
        if !on { hush(); return }
        if !built { build() }
        if !running {
            clock = now; if !offline { guard engine.outputNode.outputFormat(forBus: 0).channelCount > 0 else { return }; engine.prepare(); do { try engine.start() } catch { return } }
            running = true; fade = 0; watch()
        }
        clock = now; ears = e; fade += (1 - fade) * min(1, dt * 2.5); engine.mainMixerNode.outputVolume = loud * fade
        mix(beds, dt); for s in shots { if s.late > 0.01 { if waiting.count < 160 { waiting.append((now + Double(s.late), s)) } } else { fire(s) } }
        if !waiting.isEmpty { let due = waiting.filter { $0.0 <= now }; if !due.isEmpty { waiting.removeAll { $0.0 <= now }; for (_, s) in due { fire(s) } } }
        for v in singles where !v.idle { if clock > v.until { stop(v) } else { place(v, dt) } }
    }
    private func hush() { if running { silence(); engine.pause(); running = false; fade = 0 } }
    /// Looks now and then whether anyone is still listening.
    private func watch() {
        if offline { return }; queue.asyncAfter(deadline: .now() + 0.4) { [weak self] in guard let self, self.running else { return }; let quiet = CACurrentMediaTime() - self.heard
            if quiet > 0.35 { self.fade *= 0.3; self.engine.mainMixerNode.outputVolume = self.loud * self.fade }; if quiet > 1.5 { self.hush() } else { self.watch() } }
    }

    private func strength(_ d: Float, _ near: Float) -> Float { let n = near * ears.reach, far = n * 45; return d <= n ? 1 : d >= far ? 0 : (n / d) * (1 - (d - n) / (far - n)) }
    /// Puts a voice where it belongs around the listener, who always faces the same way in the engine's own space.
    private func place(_ v: Voice, _ dt: Float, start: Bool = false) {
        var g = v.gain
        if let p = v.at {
            let r = p - ears.at, d = simd_length(r), c = cosf(ears.yaw), s = sinf(ears.yaw), ahead = r.x * s + r.z * c, right = -r.x * c + r.z * s
            g *= strength(d, v.near); if !v.own { g *= ears.open }
            let far = min(1, max(0, (d - 40) / 500)) * 16, muffle = v.own ? 0 : (1 - ears.open) * 30; v.node.obstruction = -min(60, far + muffle + v.dull)
            let k = max(d, 0.25); v.node.position = AVAudio3DPoint(x: right / k * min(k, 40), y: r.y / k * min(k, 40), z: -ahead / k * min(k, 40)); v.node.reverbBlend = ears.room ? 0.34 : min(0.30, 0.03 + d / 1200)
            if v.doppler { if !start, dt > 0.001 { let w = (v.last - d) / dt; v.bend += (min(1.2, max(0.84, 1 + w / 340)) - v.bend) * min(1, dt * 6) }; v.last = d }
        } else { v.node.position = AVAudio3DPoint(x: v.side * 3, y: 0.6, z: -1.6); g *= v.own ? 1 : ears.open; v.node.obstruction = v.own ? 0 : -(1 - ears.open) * 30; v.node.reverbBlend = ears.room && v.own ? 0.15 : 0 }
        if start, !v.loop { v.now = g } else { v.now += (g - v.now) * min(1, dt * (v.loop ? 3.2 : 14)) }
        v.node.volume = v.now; v.node.rate = max(0.5, min(2, v.rate * v.bend))
    }

    private func mix(_ beds: [Bed], _ dt: Float) {
        for v in loops { v.wanted = false }
        /// What lies all around is played twice, from both sides and out of step, so that it has width.
        var list: [(Bed, Float, String)] = []; for b in beds { if b.at == nil { list.append((b, -1, b.id + "<")); list.append((b, 1, b.id + ">")) } else { list.append((b, 0, b.id)) } }
        func value(_ b: Bed) -> Float { b.gain * (b.at.map { strength(simd_distance($0, ears.at), b.near) } ?? 1) }
        list = list.filter { value($0.0) > 0.004 }.sorted { value($0.0) > value($1.0) }; if list.count > 22 { list.removeLast(list.count - 22) }
        for (b, side, id) in list {
            if let v = loops.first(where: { $0.id == id && $0.sound == b.sound }) { v.wanted = true; v.at = b.at; v.gain = b.gain * (side == 0 ? 1 : 0.72); v.near = b.near; v.rate = b.rate; v.dull = b.dull; continue }
            guard let c = clip(b.sound), let v = loops.first(where: \.idle), let whole = c.parts.first else { continue }
            v.idle = false; v.id = id; v.sound = b.sound; v.wanted = true; v.at = b.at; v.gain = b.gain * (side == 0 ? 1 : 0.72); v.near = b.near; v.rate = b.rate; v.side = side; v.doppler = b.doppler; v.dull = b.dull; v.bend = 1; v.now = 0; v.own = b.id.hasPrefix("in:"); v.born = clock
            var h: UInt32 = 7; for u in b.id.utf8 { h = h &* 31 &+ UInt32(u) }; let n = Int(whole.frameLength), at = (Int(h % 9973) * n / 9973 + (side > 0 ? n / 2 : 0)) % n
            if at > 64, n - at > 64, let rest = Self.cut(whole.floatChannelData![0], at, n - at, whole.format) { v.node.scheduleBuffer(rest) }
            v.node.scheduleBuffer(whole, at: nil, options: .loops); place(v, dt, start: true); v.node.play()
        }
        for v in loops where !v.idle { if !v.wanted { v.gain = 0 }; place(v, dt); if !v.wanted, v.now < 0.002 { stop(v) } }
    }

    private func fire(_ s: Shot) {
        let d = simd_distance(s.at, ears.at), own = s.pair, want = s.gain * strength(d, s.near) * (own ? 1 : ears.open); if want < 0.006 { return }
        var b = s.buffer
        if b == nil { guard let c = clip(s.sound), !c.loop else { return }; var k = turn[s.sound] ?? Int.random(in: 0..<c.parts.count); k = c.parts.count < 3 ? k + 1 : k + 1 + Int.random(in: 0...1); turn[s.sound] = k; b = c.parts[k % c.parts.count] }
        guard let b, b.format.sampleRate == Self.rate else { return }
        // The same voice does not talk over itself, and the faintest sound makes room for a new one.
        if let q = s.voice, let v = singles.first(where: { $0.key == q && !$0.idle }) { stop(v) }
        var v = singles.first(where: \.idle); if v == nil, let w = singles.min(by: { $0.now < $1.now }), w.now < want { stop(w); v = w }; guard let v else { return }
        v.idle = false; v.at = s.at; v.gain = s.gain; v.near = s.near; v.rate = s.rate; v.dull = s.dull; v.own = own; v.bend = 1; v.key = s.voice; v.until = clock + Double(b.frameLength) / Self.rate / Double(max(0.5, min(2, s.rate))) + 0.06; v.born = clock
        v.node.scheduleBuffer(b); place(v, 0, start: true); v.node.play()
    }
    /// Someone speaking walks on: keeps the voice with them.
    func follow(_ places: [UInt64: SIMD3<Float>]) { if places.isEmpty { return }; queue.async { [self] in for v in singles where !v.idle { if let k = v.key, let p = places[k] { v.at = p } } } }

    // MARK: Without speakers

    /// Dev tool: how the live engine is doing.
    var state: String { queue.sync { "running \(running) engine \(engine.isRunning) voices \((loops + singles).filter { !$0.idle }.count) clips \(clips.count) fade \(fade) at \(running ? engine.outputNode.outputFormat(forBus: 0).sampleRate : 0) Hz" } }

    /// Dev tool: renders a scene to a file instead of playing it. `tick` is asked sixty times a second what there is to hear.
    static func render(seconds: Double, to url: URL, tick: (Double, Float) -> (Ears, [Bed], [Shot])) -> String {
        let s = SoundEngine(offline: true), f = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!; do { try s.engine.enableManualRenderingMode(.offline, format: f, maximumFrameCount: 4096) } catch { return "no offline rendering: \(error)" }
        s.build(); do { try s.engine.start() } catch { return "no engine: \(error)" }
        guard let out = try? AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]), let b = AVAudioPCMBuffer(pcmFormat: s.engine.manualRenderingFormat, frameCapacity: 4096) else { return "cannot write \(url.path)" }
        let dt: Float = 1 / 60; var most = 0, played: [String: Int] = [:], beds: [String: Float] = [:], slow = 0.0
        for k in 0..<Int(seconds * 60) {
            let t = Double(k) / 60, t0 = CACurrentMediaTime(), (e, bs, shots) = tick(t, dt); slow = max(slow, CACurrentMediaTime() - t0); for q in shots { played[q.buffer == nil ? q.sound : "voice", default: 0] += 1 }; for q in bs { beds[q.sound] = max(beds[q.sound] ?? 0, q.gain * (q.at.map { s.ears = e; return s.strength(simd_distance($0, e.at), q.near) } ?? 1)) }
            s.take(e, bs, shots, now: 1000 + t, dt: dt); s.engine.mainMixerNode.outputVolume = 0.8; most = max(most, (s.loops + s.singles).filter { !$0.idle }.count)
            _ = try? s.engine.renderOffline(735, to: b); try? out.write(from: b)
        }
        s.engine.stop(); return "most voices \(most), slowest tick \(String(format: "%.1f", slow * 1000)) ms\n  loops " + beds.filter { $0.value > 0.004 }.sorted { $0.value > $1.value }.map { String(format: "%@ %.2f", $0.key, $0.value) }.joined(separator: ", ") + "\n  shots " + played.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
    }
}
