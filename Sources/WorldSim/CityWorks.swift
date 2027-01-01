import Foundation
import simd

/// The building sites of a city: what is going up, since when, and how far it has come.
///
/// Every site belongs to a real building of the town. Its finished shape is made first and then taken apart again: pegs and string,
/// trenches, footings, walls rising course by course behind scaffolding, rafters, the roof laid from the eaves up, and glazing last.
/// The calendar drives it, so an hour shows men at work and a season shows a house.
final class CityWorks {
    struct Job { var key: UInt64, start: Double, length: Double, hall: Bool }
    /// What a town is building, kept for as long as the game runs.
    final class Book {
        private let lock = NSLock()
        private var jobs: [UInt64: Job] = [:], built: Set<UInt64> = [], rest = -Double.infinity, opened = false, count = 0
        /// Changes when something is finished and the town has to be drawn anew.
        private(set) var version = 0
        func job(_ k: UInt64) -> Job? { lock.lock(); defer { lock.unlock() }; return jobs[k] }
        func done(_ k: UInt64) -> Bool { lock.lock(); defer { lock.unlock() }; return built.contains(k) }
        var keys: Set<UInt64> { lock.lock(); defer { lock.unlock() }; return built.union(jobs.values.filter { !$0.hall }.map(\.key)) }
        var homes: Int { lock.lock(); defer { lock.unlock() }; return jobs.values.lazy.filter { !$0.hall }.count }
        func wantsHall(_ day: Double) -> Bool { lock.lock(); defer { lock.unlock() }; return day >= rest && !jobs.values.contains { $0.hall } }
        /// Work begins. Those first seen when a city is opened are already some way along.
        func begin(_ k: UInt64, day: Double, length: Double, hall: Bool, from: Double? = nil) -> Job {
            lock.lock(); defer { lock.unlock() }; let f = hall ? 0.44 : [0.46, 0.14, 0.70, 0.30, 0.84, 0.56, 0.22][count % 7]; var j = Job(key: k, start: opened ? day : day - length * f, length: length, hall: hall); if !hall { count += 1 }
            if let from { j.start = from }; if let p = CityWorks.pinned { j.start = day - length * p }; jobs[k] = j; built.remove(k); return j
        }
        func open() { lock.lock(); opened = true; lock.unlock() }
        /// Strikes off what is finished. Returns whether anything was.
        @discardableResult func look(_ day: Double) -> Bool {
            lock.lock(); defer { lock.unlock() }; var news = false; for (k, j) in jobs { if day < j.start - 2 { jobs[k]!.start = day } else if day >= j.start + j.length { jobs[k] = nil; news = true; if j.hall { rest = day + 500 } else { built.insert(k) } } }; if news { version += 1 }; return news
        }
        /// Forgets sites whose ground is no longer there.
        func keep(_ sites: Set<UInt64>, _ houses: Set<UInt64>) { lock.lock(); jobs = jobs.filter { sites.contains($0.key) }; built.formIntersection(houses); lock.unlock() }
    }
    private static let lock = NSLock()
    private static var books: [UInt64: Book] = [:]
    /// Dev tool: how far along every new site is.
    static var pinned: Double?
    static func book(_ seed: UInt64) -> Book { lock.lock(); defer { lock.unlock() }; if let b = books[seed] { return b }; let b = Book(); books[seed] = b; return b }

    /// What can be heard from a site: steady sounds, and single ones with how often a minute and how loud.
    struct Noise { var id: Int, pos: SIMD3<Float>, height: Float, beds: [(String, Float)], shots: [(String, Float, Float)] }

    enum Kind { case hut, house, frame, stones, pyramid }
    /// How many homes a town has under way at once.
    static func want(_ pop: Double) -> Int { pop < 20 ? 0 : pop < 150 ? 1 : pop < 1000 ? 2 : pop < 6000 ? 3 : pop < 60_000 ? 5 : 7 }

    // MARK: One site

    final class Site {
        let id: Int, job: Job, pos: SIMD2<Float>, y: Float, yaw: Float, w: Float, d: Float, era: Int, kind: Kind, what: String
        /// Clear ground before the building and at its sides, in metres.
        let front: Float, side: Float
        private let full: [CityVertex], ground: CityGround, c: Float, s: Float, seed: UInt64
        let top: Float, eaves: Float
        private var masonry = false, thatched = false, parts: [(range: [Int], angle: Float, low: SIMD3<Float>, high: SIMD3<Float>, lintel: Bool)] = []
        private typealias V = SIMD3<Float>

        /// `mesh`: the finished building in its own frame.
        init(id i: Int, job j: Job, mesh: [CityVertex], pos p: SIMD2<Float>, y h: Float, yaw a: Float, w ww: Float, d dd: Float, era e: Int, kind k: Kind, front f: Float, side sd: Float, what n: String, ground g: CityGround) {
            id = i; job = j; full = mesh; pos = p; y = h; yaw = a; w = ww; d = dd; era = e; kind = k; front = f; side = sd; what = n; ground = g; c = cosf(a); s = sinf(a); seed = j.key
            var hi: Float = 0, eave: Float = 1e9, wallArea: [Int: Float] = [:], straw: Float = 0
            for t in stride(from: 0, to: mesh.count - 2, by: 3) {
                let (A, B, C) = (mesh[t], mesh[t + 1], mesh[t + 2]), q = [A.pos.y, B.pos.y, C.pos.y].map { $0 / cityMetre }, area = simd_length(simd_cross(Self.xyz(B.pos - A.pos), Self.xyz(C.pos - A.pos))) * 0.5 / (cityMetre * cityMetre), code = Int(A.normal.w), m = code & 127 == Mat.facade(0, 0) & 127 ? code >> 11 & 63 : code
                hi = max(hi, q.max()!); let n = A.normal.y; if n > 0.2, n < 0.96, area > 0.5, q.min()! > 1.2 { eave = min(eave, q.min()!); if m == Mat.thatch { straw += area } } else if abs(n) < 0.15 { wallArea[m, default: 0] += area }
            }
            top = max(hi, 2); eaves = eave < 1e8 ? min(eave + 0.45, hi) : hi; let main = wallArea.max { $0.value < $1.value }?.key ?? Mat.brick
            masonry = ![Mat.weathered, Mat.planks, Mat.bark, Mat.bark, Mat.thatch].contains(main) && kind != .hut; thatched = straw > 6
            if kind == .stones { separate() }
        }
        private static func xyz(_ v: SIMD4<Float>) -> SIMD3<Float> { SIMD3(v.x, v.y, v.z) }
        /// How far the work is, in the steps in which it is drawn.
        func progress(_ day: Double) -> Float { let p = min(1, max(0, (day - job.start) / max(job.length, 0.1))); return Float((p * 72).rounded(.down) / 72) }
        /// A point of the site's own frame (metres) in the world, and the height of the land there above the building's floor.
        func at(_ x: Float, _ z: Float) -> SIMD2<Float> { pos + SIMD2(x * c + z * s, -x * s + z * c) * cityMetre }
        private func land(_ x: Float, _ z: Float) -> Float { (ground.height(at(x, z)) - y) / cityMetre }
        /// Whether a point is within the walls as far as they stand, or so near that the camera would look through them.
        func inside(_ q: SIMD3<Float>, _ p: Float) -> Bool { let v = (SIMD2(q.x, q.z) - pos) / cityMetre, x = v.x * c - v.y * s, z = v.x * s + v.y * c; return abs(x) < w / 2 + 0.5 && abs(z) < d / 2 + 0.5 && (q.y - y) / cityMetre < walls(p) + 0.3 }
        var center: SIMD3<Float> { SIMD3(pos.x, y + top * 0.4 * cityMetre, pos.y) }
        var radius: Float { (max(w, d) + top + 8) * cityMetre }

        private func ss(_ a: Float, _ b: Float, _ x: Float) -> Float { min(1, max(0, (x - a) / (b - a))) }
        /// How high the walls stand, and the bare frame that runs ahead of them.
        func walls(_ p: Float) -> Float { switch kind { case .frame: return p < 0.24 ? -0.4 + 0.9 * ss(0.12, 0.24, p) : 0.5 + (top - 0.5) * ss(0.28, 0.82, p); case .pyramid: return top * ss(0.06, 0.97, p); default: return p < 0.20 ? -0.5 + 0.95 * ss(0.10, 0.20, p) : 0.45 + (top - 0.45) * ss(0.20, 0.64, p) } }
        func frame(_ p: Float) -> Float { kind == .frame ? top * ss(0.16, 0.66, p) : 0 }
        private var scaffolded: Bool { kind != .hut && kind != .stones && kind != .pyramid && era >= 1 && top > 3.2 }
        /// How high the scaffold reaches.
        func scaffold(_ p: Float) -> Float { guard scaffolded else { return 0 }; let h = min(walls(p), kind == .frame ? top : eaves + 0.6); return p < 0.24 ? 0 : p > 0.90 ? eaves * (1 - ss(0.90, 0.98, p)) : max(h + 0.4, 1.9) }
        /// The boards people stand on for work at a height.
        func deck(_ p: Float) -> Float { let s = scaffold(p); return s < 1.8 ? 0 : 1.9 * floorf(min(s, kind == .frame ? top : eaves + 0.6) / 1.9 + 0.02) }

        // MARK: Stones raised one by one

        private func separate() {
            var parent = Array(0..<(full.count / 3)); func root(_ i: Int) -> Int { var i = i; while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }; return i }
            var seen: [SIMD3<Int32>: Int] = [:]; for (i, v) in full.enumerated() { let k = SIMD3<Int32>(Self.xyz(v.pos) * 20_000, rounding: .toNearestOrEven), t = i / 3; if t >= parent.count { break }; if let o = seen[k] { parent[root(t)] = root(o) } else { seen[k] = t } }
            var g: [Int: [Int]] = [:]; for t in parent.indices { g[root(t), default: []].append(t) }
            for (_, r) in g { var lo = V(repeating: 1e9), hi = V(repeating: -1e9); for t in r { for j in 0..<3 { let q = Self.xyz(full[t * 3 + j].pos); lo = simd_min(lo, q); hi = simd_max(hi, q) } }; let m = (lo + hi) / 2; parts.append((r, atan2f(m.z, m.x), lo, hi, lo.y > 1.0 * cityMetre)) }
            parts.sort { ($0.lintel ? 1 : 0, $0.angle) < ($1.lintel ? 1 : 0, $1.angle) }
        }
        /// The stone being raised now, and how upright it stands.
        private func raising(_ p: Float) -> (Int, Float) { let x = ss(0.05, 0.97, p) * Float(parts.count), i = min(parts.count - 1, Int(x)); return (i, x - Float(i)) }

        // MARK: The mesh at one stage

        func mesh(_ p: Float) -> [CityVertex] {
            var a = CityArchitect(); a.era = era; a.rng = SplitMix64(seed: seed ^ 0x57_4F52_4B53); a.f.place(x: 0, y: 0, z: 0, yaw: 0)
            soil(&a, p); let H = walls(p)
            switch kind {
            case .stones: stones(&a, p)
            case .hut: pegs(&a, p); poles(&a, p); cut(&a.f, below: 0.1 + (top + 0.1) * ss(0.30, 0.94, p), from: 0.28, p, shell: false)
            default:
                pegs(&a, p); trench(&a, p); if p > 0.10 { cut(&a.f, below: p >= 0.64 && kind != .pyramid && kind != .frame ? top + 9 : H, from: 0.10, p, shell: true) }
                if kind == .frame { skeleton(&a, p) }; if kind == .pyramid { ramp(&a, H) } else { if p > 0.60, p < 0.90 { rafters(&a, p) }; stage(&a, p); crane(&a, p) }
            }
            stores(&a, p)
            var out = a.f.out; for i in out.indices { let q = out[i].pos, n = out[i].normal; out[i].pos = SIMD4(q.x * c + q.z * s + pos.x, q.y + y, -q.x * s + q.z * c + pos.y, 1); out[i].normal = SIMD4(n.x * c + n.z * s, n.y, -n.x * s + n.z * c, n.w) }; return out
        }

        /// Trodden earth all over the plot, lying on the land as it is.
        private func soil(_ a: inout CityArchitect, _ p: Float) {
            if p > 0.97 { return }; let X = w / 2 + min(side, 2.2), z0 = -d / 2 - min(side, 2.2), z1 = d / 2 + front * (era >= 9 && side < 1 ? 0.2 : 0.95), n = 9; func q(_ i: Int, _ j: Int) -> V { let edge = i == 0 || j == 0 || i == n || j == n, x = -X + 2 * X * Float(i) / Float(n), z = z0 + (z1 - z0) * Float(j) / Float(n); return V(x, land(x, z) + (edge ? -0.05 : 0.045), z) }
            for i in 0..<n { for j in 0..<n { let k = rgb(0.20, 0.145, 0.095) * (0.85 + 0.3 * CityGround.hash(Float(i) + Float(seed % 91), Float(j))); a.f.quad(q(i, j), q(i + 1, j), q(i + 1, j + 1), q(i, j + 1), Mat.soil, k, hint: V(0, 1, 0)) } }
        }
        private func pegs(_ a: inout CityArchitect, _ p: Float) {
            guard p < 0.16 else { return }; let wood = rgb(0.36, 0.26, 0.15), cord = rgb(0.62, 0.58, 0.47); let e: Float = 0.5, X = w / 2, Z = d / 2; func g(_ x: Float, _ z: Float) -> V { V(x, land(x, z), z) }
            for sx in [Float(-1), 1] { for sz in [Float(-1), 1] { for (x, z) in [(sx * (X + e), sz * Z), (sx * X, sz * (Z + e))] { let q = g(x, z); a.f.beam(q - V(0, 0.2, 0), q + V(0, 0.55, 0), 0.05, Mat.bark, wood) } } }
            for sz in [Float(-1), 1] { a.f.beam(g(-X - e, sz * Z) + V(0, 0.42, 0), g(X + e, sz * Z) + V(0, 0.42, 0), 0.012, Mat.linen, cord) }; for sx in [Float(-1), 1] { a.f.beam(g(sx * X, -Z - e) + V(0, 0.42, 0), g(sx * X, Z + e) + V(0, 0.42, 0), 0.012, Mat.linen, cord) }
        }
        private func trench(_ a: inout CityArchitect, _ p: Float) {
            let k = ss(0.03, 0.12, p); guard k > 0, p < 0.24, kind != .pyramid else { return }; let X = w / 2, Z = d / 2, runs = [(V(-X, 0, Z), V(X, 0, Z)), (V(X, 0, Z), V(X, 0, -Z)), (V(X, 0, -Z), V(-X, 0, -Z)), (V(-X, 0, -Z), V(-X, 0, Z))], dark = rgb(0.055, 0.038, 0.026), heap = rgb(0.235, 0.165, 0.105); let total = k * 4
            for (i, r) in runs.enumerated() { let f = min(1, max(0, total - Float(i))); if f <= 0 { continue }; let dir = simd_normalize(r.1 - r.0), n = V(-dir.z, 0, dir.x), L = simd_distance(r.0, r.1) * f, m = max(1, Int(L / 1.3))
                for j in 0..<m { let u = r.0 + dir * (L * Float(j) / Float(m)), v = r.0 + dir * (L * Float(j + 1) / Float(m)); func q(_ b: V, _ o: Float) -> V { let x = b + n * o; return V(x.x, land(x.x, x.z) + 0.06, x.z) }
                    a.f.quad(q(u, -0.38), q(v, -0.38), q(v, 0.38), q(u, 0.38), Mat.soil, dark, hint: V(0, 1, 0)); let h = q((u + v) / 2, 0.85 * (i == 0 || side > 1 ? 1 : -1)); a.f.dome(h.x, h.y - 0.12, h.z, V(a.r(0.5, 0.75), a.r(0.22, 0.42), a.r(0.35, 0.5)), 0, 1.57, 7, 3, Mat.soil, heap * a.r(0.8, 1.15)) } }
        }

        /// The finished building as far as it stands: everything below `H`, with the thickness of its walls showing where they stop.
        private func cut(_ f: inout CityForge, below H: Float, from: Float, _ p: Float, shell: Bool) {
            let h = H * cityMetre, wall = 0.34 * cityMetre, bare = p < 0.87, covered = kind == .hut || kind == .pyramid ? H : eaves - 0.9 + (top - eaves + 1.2) * ss(0.72, 0.89, p), roofH = covered * cityMetre, low = (eaves - 0.95) * cityMetre, open = p < 0.89 && shell; var lo = V(repeating: 1e9), hi = V(repeating: -1e9)
            func level(_ q: V) -> Float { h + (H > top || kind == .pyramid ? 0 : 0.28 * cityMetre * sinf(q.x * 21 + q.z * 27 + Float(seed % 7))) }      // one end of a wall is always a little ahead of the other
            for t in stride(from: 0, to: full.count - 2, by: 3) {
                let tri = [full[t], full[t + 1], full[t + 2]], n = Self.xyz(tri[0].normal), y0 = min(tri[0].pos.y, tri[1].pos.y, tri[2].pos.y), y1 = max(tri[0].pos.y, tri[1].pos.y, tri[2].pos.y), code = Int(tri[0].normal.w), isFacade = code & 127 == 66
                let roof = shell && kind != .pyramid && !isFacade && abs(n.y) > 0.2 && y0 > low && y1 > 1.5 * cityMetre
                if roof { if p < 0.70 || y0 >= roofH { continue } }; func height(_ v: CityVertex) -> Float { v.pos.y - (roof ? roofH : level(Self.xyz(v.pos))) }
                // Doors, panes and stoves come last.
                if bare, shell, !isFacade, [Mat.paint, Mat.glass, Mat.emissive].contains(code & 127), !roof { continue }
                let g = tri.map(height); if g.allSatisfy({ $0 > 0 }) { continue }; var poly: [CityVertex] = [], edge: [V] = []
                if g.allSatisfy({ $0 <= 0 }) { poly = tri } else { for i in 0..<3 { let j = (i + 1) % 3; if g[i] <= 0 { poly.append(tri[i]) }; if (g[i] <= 0) != (g[j] <= 0) { let k = g[i] / (g[i] - g[j]); var v = tri[i]; v.pos += (tri[j].pos - tri[i].pos) * k; v.uv += (tri[j].uv - tri[i].uv) * k; v.normal = tri[i].normal; poly.append(v); edge.append(Self.xyz(v.pos)) } } }
                guard poly.count > 2 else { continue }; if bare, isFacade, kind != .frame { for i in poly.indices { poly[i].uv.w = -abs(poly[i].uv.w) } }      // openings without frames or panes
                for i in 1..<(poly.count - 1) { f.out += [poly[0], poly[i], poly[i + 1]] }
                guard open, !roof, abs(n.y) < 0.15, y1 - y0 > 0.9 * cityMetre || isFacade, simd_length(simd_cross(Self.xyz(tri[1].pos - tri[0].pos), Self.xyz(tri[2].pos - tri[0].pos))) > 1.2 * cityMetre * cityMetre else { continue }
                let m = isFacade ? code >> 11 & 63 : code, tint = Self.xyz(tri[0].color), back = -n * wall, N = SIMD4(-n, Float(m))
                for i in 1..<(poly.count - 1) { for v in [poly[0], poly[i], poly[i + 1]] { f.out.append(CityVertex(pos: v.pos + SIMD4(back, 0), normal: N, color: SIMD4(tint * 0.72, 0), uv: .zero)) } }
                if edge.count == 2 { let q = [edge[0], edge[1], edge[1] + back, edge[0] + back]; for i in [0, 1, 2, 0, 2, 3] { f.out.append(CityVertex(pos: SIMD4(q[i], 1), normal: SIMD4(0, 1, 0, Float(m)), color: SIMD4(tint * 1.05, 0), uv: .zero)) }; for v in edge { lo = simd_min(lo, v); hi = simd_max(hi, v) } }
            }
            if kind == .pyramid, lo.x < hi.x { let y = h / cityMetre - 0.02, k = 1 / cityMetre; f.quad(V(lo.x * k, y, hi.z * k), V(hi.x * k, y, hi.z * k), V(hi.x * k, y, lo.z * k), V(lo.x * k, y, lo.z * k), Mat.castle, rgb(0.36, 0.30, 0.21), hint: V(0, 1, 0)) }
            // Floors are laid as the walls pass them.
            if shell, kind == .house, p < 0.90 { let fl: Float = era < 5 ? 2.7 : 3.1; var y = fl; while y < min(H, eaves) - 0.4 { f.box(-w / 2 + 0.4, w / 2 - 0.4, y - 0.14, y, -d / 2 + 0.4, d / 2 - 0.4, Mat.planks, rgb(0.28, 0.20, 0.12), bottom: true); y += fl } }
        }

        /// Poles stuck in a ring and tied together over the middle: the bones of a hut.
        private func poles(_ a: inout CityArchitect, _ p: Float) {
            let k = ss(0.06, 0.30, p); guard k > 0, p < 0.96 else { return }; let n = 14, X = w * 0.36, Z = d * 0.36, t = max(1.9, top * 0.93), col = rgb(0.22, 0.155, 0.095)
            for i in 0..<Int(Float(n) * k + 0.99) where i < n { let g = Float(i) / Float(n) * 2 * .pi + 1.57, x = cosf(g) * X, z = sinf(g) * Z; if abs(g - 1.57) < 0.2 { continue }; a.stick([V(x, land(x, z) - 0.3, z), V(x * 0.96, t * 0.52, z * 0.96), V(x * 0.55, t * 0.86, z * 0.55), V(-x * 0.05, t, -z * 0.05)], 0.045, 0.022, Mat.bark, col) }
            if k > 0.6 { for (y, r) in [(Float(0.30), Float(0.99)), (0.62, 0.88), (0.84, 0.62)] { for i in 0..<18 { let g0 = Float(i) / 18 * 2 * .pi, g1 = Float(i + 1) / 18 * 2 * .pi; a.f.beam(V(cosf(g0) * X * r, t * y, sinf(g0) * Z * r), V(cosf(g1) * X * r, t * y, sinf(g1) * Z * r), 0.030, Mat.bark, col * 1.25) } } }
        }

        /// Rafters and battens under what will be the roof, from its own slopes.
        private func rafters(_ a: inout CityArchitect, _ p: Float) {
            let k = ss(0.60, 0.70, p), u = cityMetre, col = rgb(0.38, 0.27, 0.16), step: Float = 0.75; var n = 0
            for t in stride(from: 0, to: full.count - 2, by: 3) { let m = V(full[t].normal.x, full[t].normal.y, full[t].normal.z); if m.y < 0.2 || m.y > 0.97 || Int(full[t].normal.w) & 127 == 66 { continue }
                let q = (0..<3).map { Self.xyz(full[t + $0].pos) / u }, area = simd_length(simd_cross(q[1] - q[0], q[2] - q[0])) / 2; if area < 1.2 || min(q[0].y, q[1].y, q[2].y) < eaves - 0.95 || n > 260 { continue }
                let side = simd_normalize(simd_cross(m, V(0, 1, 0))); func line(_ dir: V, _ gap: Float, _ off: Float, _ thick: Float) {
                    let g = q.map { simd_dot($0, dir) }; var x = (g.min()! / gap).rounded(.up) * gap; while x < g.max()! { var e: [V] = []; for i in 0..<3 { let j = (i + 1) % 3; if (g[i] < x) != (g[j] < x) { e.append(q[i] + (q[j] - q[i]) * ((x - g[i]) / (g[j] - g[i]))) } }
                        if e.count == 2, simd_distance(e[0], e[1]) > 0.25, CityGround.hash(x * 3.1, Float(seed % 97)) < k || k >= 1 { a.f.beam(e[0] - m * off, e[1] - m * off, thick, Mat.planks, col); n += 1 }; x += gap } }
                line(side, step, 0.16, 0.11); if p > 0.68 { line(V(0, 1, 0), 0.42, 0.06, 0.05) } }
        }

        /// Columns and floors of a tall building, ahead of its walls.
        private func skeleton(_ a: inout CityArchitect, _ p: Float) {
            let F = frame(p), H = walls(p), fl: Float = 3.3; if p > 0.84 || F < 0.5 { return }; let n = max(2, Int(w / 5.5)), m = max(2, Int(d / 5.5)), X = w / 2 - 0.5, Z = d / 2 - 0.5, conc = rgb(0.40, 0.39, 0.37), steel = era >= 10 && seed % 3 == 0
            let first = max(0, Int(H / fl) - 1), last = Int(F / fl); for k in first...max(first, last) { let y = Float(k) * fl; if y > F { break }; if k > 0 { a.f.box(-X, X, y - 0.24, y, -Z, Z, Mat.concrete, conc, top: Mat.concrete, topCol: conc * (k >= last ? 1 : 0.26)); a.f.quad(V(-X, y - 0.24, Z), V(X, y - 0.24, Z), V(X, y - 0.24, -Z), V(-X, y - 0.24, -Z), Mat.concrete, conc * 0.35, hint: V(0, -1, 0)) }
                let up = min(y + fl, F); for i in 0...n { for j in 0...m where i == 0 || j == 0 || i == n || j == m || k >= last - 1 { let x = -X + 2 * X * Float(i) / Float(n), z = -Z + 2 * Z * Float(j) / Float(m); steel ? a.f.beam(V(x, y, z), V(x, up, z), 0.28, Mat.paint, rgb(0.30, 0.085, 0.045)) : a.f.box(x - 0.2, x + 0.2, y, up, z - 0.2, z + 0.2, Mat.concrete, conc * 0.95) } }
                if k >= last - 1, up >= y + fl - 0.1 { for i in 0..<Int(w / 1.6) { let x = -X + 0.6 + Float(i) * 1.6; a.f.beam(V(x, up, -Z + 0.5), V(x, up, Z - 0.5), 0.10, Mat.planks, rgb(0.42, 0.31, 0.18)) } } }
            let low = Float(first) * fl, cx = min(2.6, X * 0.4), cz = min(2.2, Z * 0.4); a.f.box(-cx + 1, cx + 1, low, F + (p < 0.66 ? 1.6 : 0), -cz - 0.8, cz - 0.8, Mat.concreteWorn, conc * 0.55)      // lifts and stairs go up first
            // Starter bars stand out of the last columns.
            if !steel { for i in 0...n { for j in 0...m { let x = -X + 2 * X * Float(i) / Float(n), z = -Z + 2 * Z * Float(j) / Float(m); for (u, v) in [(Float(-0.12), Float(-0.12)), (0.12, 0.12), (-0.12, 0.12), (0.12, -0.12)] { a.f.beam(V(x + u, F, z + v), V(x + u, F + 1.0, z + v), 0.03, Mat.metal, rgb(0.24, 0.12, 0.07)) } } } }
        }

        /// A bank of earth up which the blocks are dragged.
        private func ramp(_ a: inout CityArchitect, _ H: Float) {
            guard H > 0.4 else { return }; let z0 = d / 2 * (1 - 0.75 * H / top), L = max(front, H * 2.6), g = land(0, d / 2 + L), c = rgb(0.30, 0.22, 0.14), W: Float = 2.0
            let t0 = V(-W, H, z0), t1 = V(W, H, z0), b0 = V(-W, g, z0 + L), b1 = V(W, g, z0 + L); a.f.quad(b0, b1, t1, t0, Mat.soil, c, hint: V(0, 1, 0)); for s in [Float(-1), 1] { a.f.tri(V(s * W, H, z0), V(s * W, g, z0 + L), V(s * (W + H * 0.5), -0.3, z0 - 0.4), Mat.soil, c * 0.85, hint: V(s, 0.5, 0)) }
            for i in 0..<Int(L / 0.9) { let f = Float(i) * 0.9 / L, y = g + (H - g) * f + 0.03, z = z0 + L * (1 - f); a.f.beam(V(-1.2, y, z), V(1.2, y, z), 0.10, Mat.bark, rgb(0.24, 0.17, 0.10)) }
            let f: Float = 0.45, y = g + (H - g) * f + 0.12, z = z0 + L * (1 - f); a.f.box(-0.75, 0.75, y, y + 0.14, z - 0.9, z + 0.9, Mat.bark, rgb(0.24, 0.17, 0.10)); a.f.box(-0.6, 0.6, y + 0.14, y + 0.95, z - 0.7, z + 0.7, Mat.sandstone, rgb(0.46, 0.39, 0.27))
        }

        private func stones(_ a: inout CityArchitect, _ p: Float) {
            guard !parts.isEmpty else { return }; let (now, f) = raising(p), u = cityMetre, k = f * f * (3 - 2 * f)
            for (i, q) in parts.enumerated() where i <= now { let m = (q.low + q.high) / 2, out = simd_normalize(V(m.x, 0, m.z) + V(0.0001, 0, 0)), axis = V(-out.z, 0, out.x), foot = V(m.x, 0, m.z) + out * 0.3 * u, turn = simd_quatf(angle: (1 - k) * -1.45, axis: axis)
                for t in q.range { for j in 0..<3 { var v = full[t * 3 + j]; if i == now { if q.lintel { v.pos.y -= q.low.y * (1 - k); v.pos += SIMD4(out * 1.6 * u * (1 - min(1, k * 2)), 0) } else { let r = turn.act(Self.xyz(v.pos) - foot) + foot, n = turn.act(Self.xyz(v.normal)); v.pos = SIMD4(r, 1); v.normal = SIMD4(n, v.normal.w) } }; a.f.out.append(v) } }
                if i == now { let m = m / u, out3 = out, wood = rgb(0.24, 0.17, 0.10), tip = m + V(0, 2.2, 0); if !q.lintel { for s in [Float(-1), 1] { let b = m - out3 * 2.0 + axis * s * 1.3; a.stick([V(b.x, 0, b.z), V(tip.x - out3.x * 1.2, 3.6, tip.z - out3.z * 1.2)], 0.10, 0.07, Mat.bark, wood) }; let b = m - out3 * 9; a.f.beam(V(tip.x - out3.x * 1.2, 3.6, tip.z - out3.z * 1.2), V(b.x, 0.9, b.z), 0.05, Mat.linen, rgb(0.42, 0.34, 0.20)) }
                    else { let n = Int(q.low.y / u * k / 0.3); for y in 0..<max(1, n) { for s in [Float(-1), 1] { let yy = Float(y) * 0.3 + 0.12; if y % 2 == 0 { a.f.beam(m * V(1, 0, 1) + axis * s * 0.9 - out3 * 0.9 + V(0, yy, 0), m * V(1, 0, 1) + axis * s * 0.9 + out3 * 0.9 + V(0, yy, 0), 0.24, Mat.bark, wood) } else { a.f.beam(m * V(1, 0, 1) + out3 * s * 0.8 - axis * 1.1 + V(0, yy, 0), m * V(1, 0, 1) + out3 * s * 0.8 + axis * 1.1 + V(0, yy, 0), 0.24, Mat.bark, wood) } } } } } }
        }

        // MARK: Scaffold, crane and stores

        private func stage(_ a: inout CityArchitect, _ p: Float) {
            let S = scaffold(p); guard S > 1.8 else { return }; let steel = era >= 10, col = steel ? rgb(0.42, 0.43, 0.44) : rgb(0.36, 0.26, 0.15), m = steel ? Mat.metal : Mat.planks, t: Float = steel ? 0.05 : 0.085, board = rgb(0.38, 0.28, 0.17), low = kind == .frame && S > 14 ? S - 11 : 0
            func run(_ ax: V, _ out: V, _ half: Float, _ depth: Float) {      // one face: along `ax`, standing off along `out`
                let n = max(2, Int((half * 2 / 2.3).rounded())), o0 = depth + 0.35, o1 = depth + 1.30
                func q(_ u: Float, _ o: Float, _ y: Float) -> V { let b = ax * u + out * o; return V(b.x, y, b.z) }
                for i in 0...n { let u = -half + 2 * half * Float(i) / Float(n); for o in [o0, o1] { let g = q(u, o, 0); a.f.beam(V(g.x, max(low - 0.4, land(g.x, g.z) - 0.1), g.z), q(u, o, S + 1.0), t, m, col) } }
                var k = 1; while Float(k) * 1.9 <= S + 0.05 { let y = Float(k) * 1.9; k += 1; if y < low { continue }; let c = (q(-half - 0.2, o0 - 0.1, y), q(half + 0.2, o1 + 0.05, y)), lo = simd_min(c.0, c.1), hi = simd_max(c.0, c.1); a.f.box(lo.x, hi.x, y - 0.05, y, lo.z, hi.z, Mat.planks, board, bottom: true); for h in [Float(0.55), 1.02] { a.f.beam(q(-half, o1, y + h), q(half, o1, y + h), t * 0.8, m, col) }
                    for i in 0...n { let u = -half + 2 * half * Float(i) / Float(n); a.f.beam(q(u, depth, y - 0.09), q(u, o1 + 0.1, y - 0.09), t * 0.8, m, col) }; for i in stride(from: k % 2, to: n, by: 2) { let u0 = -half + 2 * half * Float(i) / Float(n), u1 = -half + 2 * half * Float(i + 1) / Float(n); a.f.beam(q(u0, o1, y - 1.9), q(u1, o1, y), t * 0.7, m, col) }
                    let x = half - 0.5; for s in [Float(-0.22), 0.22] { a.f.beam(q(x + s, o1 + 0.45, y - 1.9), q(x + s, o1 + 0.12, y + 0.8), 0.05, Mat.planks, board) }; for r in 0..<7 { let f = Float(r) / 7 + 0.07, yy = y - 1.9 + 2.7 * f, o = o1 + 0.45 - 0.33 * f; a.f.beam(q(x - 0.22, o, yy), q(x + 0.22, o, yy), 0.035, Mat.planks, board) } }
            }
            run(V(1, 0, 0), V(0, 0, 1), w / 2, d / 2); if side > 1.3 { run(V(0, 0, 1), V(1, 0, 0), d / 2, w / 2); run(V(0, 0, 1), V(-1, 0, 0), d / 2, w / 2); run(V(1, 0, 0), V(0, 0, -1), w / 2, d / 2) }
        }
        /// Where a tall modern site's crane turns: in the middle of the building, or nil.
        private var mast: V? { kind == .frame && top > 15 ? V(-w * 0.22, top + 9, -d * 0.12) : nil }
        private func crane(_ a: inout CityArchitect, _ p: Float) {
            guard p > 0.16, p < 0.93 else { return }
            if let m = mast { let c = rgb(0.56, 0.36, 0.03), r: Float = 0.75; for sx in [Float(-1), 1] { for sz in [Float(-1), 1] { a.f.beam(V(m.x + sx * r, 0, m.z + sz * r), V(m.x + sx * r, m.y, m.z + sz * r), 0.13, Mat.paint, c) } }; var y = max(0, walls(p) - 2), k = 0; while y < m.y - 1 { let n = min(y + 1.8, m.y), s: Float = k % 2 == 0 ? 1 : -1; k += 1; for (u, v) in [(V(-r * s, 0, r), V(r * s, 0, r)), (V(-r * s, 0, -r), V(r * s, 0, -r)), (V(r, 0, -r * s), V(r, 0, r * s)), (V(-r, 0, -r * s), V(-r, 0, r * s))] { a.f.beam(V(m.x + u.x, y, m.z + u.z), V(m.x + v.x, n, m.z + v.z), 0.06, Mat.paint, c) }; y = n }; return }
            guard era >= 3, era < 9, top > 9, p < 0.88 else { return }
            // A treadwheel crane of timber: men walk in the wheel and the stone goes up.
            let x = -w / 2 - 0.2, z = d / 2 + 2.1, h = min(16, max(6, walls(p) + 3.5)), wood = rgb(0.25, 0.175, 0.10), R: Float = 1.5, cz = z + 0.9; a.f.beam(V(x, -0.3, z), V(x, h, z), 0.32, Mat.planks, wood); a.f.beam(V(x, h - 2.6, z), V(x + 4.2, h + 1.0, z - 1.4), 0.24, Mat.planks, wood); a.f.beam(V(x, h, z), V(x + 4.2, h + 1.0, z - 1.4), 0.05, Mat.linen, rgb(0.4, 0.33, 0.2)); for (u, v) in [(Float(-1.6), Float(0)), (1.4, 0.3), (0, 2.0)] { a.f.beam(V(x + u, 0, z + v), V(x, 3.4, z), 0.16, Mat.planks, wood) }
            for o in [Float(-0.45), 0.45] { for i in 0..<16 { let g0 = Float(i) / 16 * 2 * .pi, g1 = Float(i + 1) / 16 * 2 * .pi; a.f.beam(V(x - 1.0 + cosf(g0) * R, R + 0.15 + sinf(g0) * R, cz + o), V(x - 1.0 + cosf(g1) * R, R + 0.15 + sinf(g1) * R, cz + o), 0.10, Mat.planks, wood * 1.2); if i % 2 == 0 { a.f.beam(V(x - 1.0, R + 0.15, cz + o), V(x - 1.0 + cosf(g0) * R, R + 0.15 + sinf(g0) * R, cz + o), 0.07, Mat.planks, wood) } } }; for i in 0..<16 { let g = Float(i) / 16 * 2 * .pi; a.f.beam(V(x - 1.0 + cosf(g) * R, R + 0.15 + sinf(g) * R, cz - 0.45), V(x - 1.0 + cosf(g) * R, R + 0.15 + sinf(g) * R, cz + 0.45), 0.12, Mat.planks, wood * 1.3) }
            let q = V(x + 4.2, h + 1.0, z - 1.4), low = max(1.2, h * (0.35 + 0.4 * CityGround.hash(floorf(p * 60), 3))); a.f.beam(q, V(q.x, low, q.z), 0.035, Mat.linen, rgb(0.4, 0.33, 0.2)); a.f.box(q.x - 0.45, q.x + 0.45, low - 0.55, low, q.z - 0.3, q.z + 0.3, Mat.sandstone, rgb(0.44, 0.39, 0.30), bottom: true)
        }
        /// Spots in the yard, before the building: stores, mixing place, trestle.
        func yard(_ i: Int) -> SIMD2<Float> { let z = d / 2 + (front > 2.4 ? front * 0.80 : max(1.7, front * 0.82)), x = max(2.2, w / 2 - 0.8 + min(side, 2.4) * 0.8); return [SIMD2(-x * 0.95, z), SIMD2(x * 0.15, z + 0.1), SIMD2(x * 0.92, z), SIMD2(-x * 0.38, z)][i % 4] }

        private func stores(_ a: inout CityArchitect, _ p: Float) {
            let left = 1 - ss(0.45, 0.95, p), pale = rgb(0.38, 0.28, 0.17), brick = rgb(0.36, 0.155, 0.095), stone = rgb(0.40, 0.37, 0.31); func put(_ i: Int) -> V { let q = yard(i); return V(q.x, land(q.x, q.y), q.y) }; if p > 0.96 { return }
            let A = put(0), B = put(1), C = put(2), D = put(3)
            if kind == .hut || kind == .stones { for i in 0..<Int(2 + 9 * left) { let o = Float(i % 5) * 0.14 - 0.3, y = A.y + 0.07 + Float(i / 5) * 0.12; a.stick([V(A.x - 1.3, y, A.z + o), V(A.x + 0.2, y + 0.02, A.z + o + 0.03), V(A.x + 1.5, y, A.z + o - 0.02)], 0.055, 0.035, Mat.bark, rgb(0.23, 0.16, 0.10)) }
                if kind == .hut { for i in 0..<Int(1 + 5 * left) { let x = C.x - 0.6 + Float(i % 3) * 0.55, y = C.y + 0.18 + Float(i / 3) * 0.3; a.f.cylinder(x, C.z, y - 0.18, y + 0.16, 0.22, 0.14, 9, Mat.thatch, rgb(0.37, 0.285, 0.14)) } }; return }
            if masonry {
                if era >= 6 { for k in 0..<(left > 0.5 ? 2 : 1) { let x = A.x + Float(k) * 1.15, n = max(1, Int(6 * left)); a.f.box(x - 0.5, x + 0.5, A.y, A.y + 0.12, A.z - 0.4, A.z + 0.4, Mat.planks, pale, bottom: true); for r in 0..<n { for i in 0..<4 { let bx = x - 0.48 + Float(i) * 0.24; a.f.box(bx, bx + 0.225, A.y + 0.12 + Float(r) * 0.14, A.y + 0.25 + Float(r) * 0.14, A.z - 0.37, A.z + 0.37, kind == .frame ? Mat.concrete : Mat.redBrick, (kind == .frame ? rgb(0.42, 0.41, 0.39) : brick) * a.r(0.85, 1.1)) } } } }
                else { for i in 0..<Int(3 + 9 * left) { let r = i / 5, x = A.x - 0.9 + Float(i % 5) * 0.52 + Float(r) * 0.2; era >= 3 ? a.f.box(x, x + 0.48, A.y + Float(r) * 0.32, A.y + 0.30 + Float(r) * 0.32, A.z - 0.25, A.z + 0.25, Mat.sandstone, stone * a.r(0.85, 1.15)) : a.stone(x + 0.25, A.y + Float(r) * 0.25, A.z, a.r(0.18, 0.28), stone * a.r(0.7, 1.0)) } }
                // Sand, and the trough or drum where mortar is mixed.
                a.f.dome(C.x, C.y - 0.05, C.z, V(0.95, 0.25 + 0.45 * left, 0.8), 0, 1.57, 14, 5, Mat.sand, rgb(0.42, 0.33, 0.20)); if p < 0.9 { if era >= 10 { let x = D.x; a.f.cylinder(x, D.z, D.y + 0.55, D.y + 0.95, 0.36, 0.42, 14, Mat.paint, rgb(0.55, 0.26, 0.03), closed: false); a.f.cylinder(x, D.z, D.y + 0.95, D.y + 1.30, 0.42, 0.22, 14, Mat.paint, rgb(0.55, 0.26, 0.03), closed: false); for s in [Float(-1), 1] { a.f.beam(V(x + s * 0.45, D.y, D.z - 0.3), V(x + s * 0.2, D.y + 0.7, D.z), 0.06, Mat.metal, rgb(0.2, 0.2, 0.2)); a.f.beam(V(x + s * 0.45, D.y, D.z + 0.3), V(x + s * 0.2, D.y + 0.7, D.z), 0.06, Mat.metal, rgb(0.2, 0.2, 0.2)) } } else { a.f.box(D.x - 0.7, D.x + 0.7, D.y, D.y + 0.22, D.z - 0.38, D.z + 0.38, Mat.planks, pale * 0.8); a.f.box(D.x - 0.64, D.x + 0.64, D.y + 0.16, D.y + 0.225, D.z - 0.32, D.z + 0.32, Mat.clay, rgb(0.45, 0.42, 0.37)) } }
            }
            // Timber, and a trestle to cut it on.
            for i in 0..<Int(2 + 10 * left) { let y = B.y + 0.06 + Float(i / 4) * 0.13, z = B.z + 0.45 + Float(i % 4) * 0.16; a.f.box(B.x - 1.5, B.x + 1.5, y - 0.05, y + 0.06, z - 0.07, z + 0.07, Mat.planks, pale * a.r(0.8, 1.1)) }
            if p > 0.18, p < 0.9 { for s in [Float(-0.7), 0.7] { for q in [Float(-1), 1] { a.f.beam(V(B.x + s, B.y, B.z + q * 0.28), V(B.x + s, B.y + 0.76, B.z), 0.06, Mat.planks, pale * 0.8) } }; a.f.box(B.x - 1.2, B.x + 1.2, B.y + 0.76, B.y + 0.86, B.z - 0.11, B.z + 0.11, Mat.planks, pale) }
            if thatched, p > 0.5 { for i in 0..<Int(6 * left + 2) { let x = C.x - 0.9 + Float(i % 4) * 0.42, y = C.y + Float(i / 4) * 0.4; a.f.cylinder(x, C.z - 0.9, y, y + 0.5, 0.20, 0.12, 9, Mat.thatch, rgb(0.40, 0.30, 0.14)) } }
            if era >= 10 { let z = d / 2 + front * 0.98; for i in 0..<max(2, Int((w + 2) / 2.2)) where i != max(2, Int((w + 2) / 2.2)) / 2 { let x = -w / 2 - 0.8 + Float(i) * 2.2, g = land(x, z); for s in [x, x + 2.1] { a.f.beam(V(s, g, z), V(s, g + 1.15, z), 0.05, Mat.metal, rgb(0.45, 0.45, 0.45)) }; for k in 0..<3 { a.f.box(x + Float(k) * 0.7, x + 0.35 + Float(k) * 0.7, g + 0.75, g + 1.0, z - 0.015, z + 0.015, Mat.paint, rgb(0.62, 0.10, 0.02)); a.f.box(x + 0.35 + Float(k) * 0.7, x + 0.7 + Float(k) * 0.7, g + 0.75, g + 1.0, z - 0.015, z + 0.015, Mat.paint, rgb(0.62, 0.61, 0.58)) } } }
        }

        // MARK: The crew

        var hands: Int { kind == .hut ? 4 : kind == .stones ? 8 : kind == .pyramid ? 10 : kind == .frame ? 9 : top > 9 ? 8 : 6 }
        func trade(_ j: Int) -> CityTrade { kind == .hut || kind == .stones ? .builder : [.mason, .builder, .carpenter, .builder, .mason, .builder, .carpenter, .builder, .mason, .builder][j % 10] }
        struct Hand { var x: Float, z: Float, up: Float, yaw: Float, act: CityAct, walked: Float = 0, walking = false }
        private func job(_ clip: String, _ tool: CityTool?, _ doing: String, load: CityTool? = nil, color: SIMD3<Float> = SIMD3(0.40, 0.34, 0.25)) -> CityAct { CityAct(clip: clip, tool: tool, load: load, color: color, doing: doing) }

        /// What one of the crew is doing when the work stands at `p`; `t` is how long they have been at it.
        func hand(_ j: Int, _ p: Float, _ t: Float) -> Hand {
            let A = yard(0), B = yard(1), C = yard(2), D = yard(3), X = w / 2, Z = d / 2, old = era < 3, lift = deck(p), roofing = p >= 0.64 && p < 0.90, modern = era >= 9, name = what
            func stand(_ x: Float, _ z: Float, _ yaw: Float, _ a: CityAct, up: Float = 0) -> Hand { Hand(x: x, z: z, up: up > 0 ? up : land(x, z), yaw: yaw, act: a) }
            /// To and fro with a load, and back with empty hands.
            func carry(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ out: CityAct, _ back: CityAct, _ lag: Float) -> Hand {
                let v = b - a, L = max(simd_length(v), 0.5), leg = L / 1.05, wait: Float = 5, all = 2 * (leg + wait); var x = (t + lag * all).truncatingRemainder(dividingBy: all); let there = x < leg + wait; if !there { x -= leg + wait }; let f = min(1, x / leg), q = there ? a + v * f : b - v * f, g = there ? v : -v, ease = job(x > leg ? "Look" : there ? out.clip : back.clip, x > leg ? nil : there ? out.tool : back.tool, there ? out.doing : back.doing, load: x > leg ? nil : there ? out.load : back.load, color: out.color)
                let turning = x > leg ? min(1, (x - leg) / 1.2) * .pi : 0; return Hand(x: q.x, z: q.y, up: land(q.x, q.y), yaw: atan2f(g.x, g.y) + turning, act: ease, walked: (floorf((t + lag * all) / all) * 2 * L + (there ? 0 : L) + f * L) * cityMetre, walking: x < leg)
            }
            let empty = job("Walk", nil, "going back for more"), boss = stand(C.x + 0.9, C.y - 1.3, .pi + 0.8, job(old ? "Staff" : "Write", old ? .crook : .stylus, "overseeing the building of \(name)", load: old ? nil : era >= 12 ? .screen : era < 6 ? .clayTablet : .clipboard))
            if kind == .stones || kind == .pyramid {
                if j == hands - 1 { return boss }; if kind == .stones, !parts.isEmpty { let q = parts[raising(p).0], m = (q.low + q.high) / 2 / cityMetre, o = simd_normalize(SIMD2(m.x, m.z) + 0.0001), n = SIMD2(-o.y, o.x)
                    if j < 5 { let r = SIMD2(m.x, m.z) - o * (5.2 + Float(j) * 1.25) + n * (j % 2 == 0 ? 0.35 : -0.35); return stand(r.x, r.y, atan2f(o.x, o.y), job("Haul", nil, "hauling on the rope to raise a stone")) }; let r = SIMD2(m.x, m.z) + o * 2.4 + n * (j == 5 ? 1.2 : -1.2); return stand(r.x, r.y, atan2f(-o.x, -o.y), j == 5 ? job("Dig", old ? .paddle : .spade, "packing earth round the foot of a stone") : job("Staff", .crook, "levering the stone upright")) }
                let H = walls(p), z0 = Z * (1 - 0.75 * H / top), L = max(front, H * 2.6), g = land(0, Z + L); if j < 6 { let f = min(0.95, 0.56 + Float(j / 2) * 1.3 / L), z = z0 + L * (1 - f); return Hand(x: j % 2 == 0 ? -0.5 : 0.5, z: z, up: g + (H - g) * f + 0.06, yaw: 0, act: job("Haul", nil, "dragging a block up the ramp")) }
                if j == 6 || j == 7 { return Hand(x: j == 6 ? -2.6 : 2.6, z: z0 - 0.9, up: H, yaw: j == 6 ? 1.2 : -1.0, act: job("Strike", .mallet, "dressing a block for \(name)")) }; return carry(A, SIMD2(2.6, Z + 1.2), job("WalkCarry", nil, "carrying rubble", load: .basket), empty, 0.3)
            }
            if kind == .hut {
                let skin = p > 0.34; switch j {
                case 0: return p < 0.30 ? stand(-X * 0.5, Z * 0.62, 2.6, job(p < 0.08 ? "Strike" : "Dig", p < 0.08 ? .hammerStone : .paddle, p < 0.08 ? "driving in the pegs" : "digging holes for the poles")) : stand(-X * 0.35, Z * 0.95, .pi, job("Upright", nil, skin ? "tying on the covering" : "lashing the poles together"))
                case 1: return stand(A.x + 0.2, A.y + 1.20, .pi, job("Chop", era == 0 ? .axeStone : .axe, "trimming poles for the hut"))
                case 2: return carry(skin ? C : A, SIMD2(X * 0.4, Z * 0.95), skin ? job("WalkCarry", nil, "carrying thatch for the hut", load: .sheaf) : job("WalkCarry", nil, "carrying poles for the hut", load: .firewood), empty, 0.1)
                default: return skin ? stand(X * 0.75, Z * 0.72, .pi + 0.8, job("Upright", nil, "daubing the wall with mud")) : stand(C.x, C.y, .pi, job("Gather", nil, "bundling grass for the roof", load: .sheaf)) }
            }
            let bricks: CityTool = modern || era >= 6 ? .bricks : .crate, heavy = masonry ? (modern ? "bricks" : "stone") : "timber", last = hands - 1
            if p < 0.05 { switch j { case 0: return stand(-X + 0.3, Z + 0.75, .pi, job("Strike", .mallet, "driving in the corner pegs")); case 1: return stand(X - 0.3, Z + 0.75, .pi, job("Staff", .crook, "stretching the line for the walls")); case last: return boss; default: return j % 2 == 0 ? carry(A, B, job("WalkShoulder", .planks, "bringing in timber"), empty, Float(j) * 0.17) : stand(-X + Float(j) * 1.1, Z + 0.9, .pi, job("Dig", .spade, "clearing the ground")) } }
            if p < 0.20 { switch j { case 0, 1, 3: return stand([-X * 0.55, X * 0.1, 0, X * 0.66][j], Z + 0.95, .pi, job("Dig", old ? .paddle : .spade, "digging the footings of \(name)")); case 2: return stand(X * 0.38, Z * 0.2, 2.2, job("Hoe", old ? .hoe : .pick, "breaking the ground for \(name)")); case 4: return p > 0.12 ? stand(-X * 0.1, Z * 0.72, 0, job("Strike", .mallet, "bedding the first stones")) : carry(SIMD2(0, Z + 1.1), A, job("WalkPush", nil, "wheeling earth away", load: .barrow, color: rgb(0.20, 0.14, 0.09)), empty, 0.2); case last: return boss; default: return carry(A, SIMD2(X * 0.6, Z + 1.2), job("WalkCarry", nil, "carrying \(heavy)", load: masonry ? bricks : .firewood), empty, Float(j) * 0.21) } }
            let face = Z + 0.84; func aloft(_ x: Float, _ a: CityAct) -> Hand { lift > 0 ? stand(x, face, .pi, a, up: lift + (x == 0 ? 0 : 0)) : stand(x, Z + 0.62, .pi, a) }
            if p >= 0.90 { switch j { case 0: return aloft(-X * 0.5, job("Upright", nil, modern ? "painting the front of \(name)" : "finishing the front of \(name)")); case 1: return stand(0.1, Z + 0.72, .pi, job("Bench", nil, "fitting the door")); case 2: return stand(B.x, B.y - 0.55, 0, job("Plane", .plane, "planing a door")); case 3: return stand(X * 0.5, Z + 1.2, 1.4, job("Sweep", .broom, "sweeping up the site")); case last: return boss; default: return carry(SIMD2(X * 0.4, Z + 1.2), A, job("WalkShoulder", .planks, "taking down the scaffold"), empty, Float(j) * 0.19) } }
            let roofWork = thatched ? "laying thatch on the roof" : p < 0.72 ? "nailing up the rafters" : "laying the roof"
            switch j {
            case 0: return aloft(-X * 0.62, roofing ? job("Upright", nil, roofWork) : masonry ? job("Bench", nil, modern ? "laying bricks for \(name)" : "laying stones for \(name)") : job("Upright", nil, "pegging the wall timbers"))
            case 1: return aloft(X * 0.18, roofing ? job("Upright", nil, roofWork) : masonry ? job("Bench", nil, modern ? "pointing the brickwork" : "setting a course of stone") : job("Upright", nil, "boarding the wall"))
            case 2: return stand(B.x - 0.2, B.y - 0.52, 0, job("Plane", .plane, "trimming a beam"))
            case 3: return masonry && !roofing ? stand(D.x, D.y + 0.72, .pi, job("Dig", .spade, "mixing mortar")) : carry(B, SIMD2(-X * 0.2, Z + 1.7), job("WalkShoulder", .planks, "carrying rafters"), empty, 0.4)
            case 4: return !modern && masonry ? stand(A.x + 1.7, A.y + 0.1, -1.57, job("Strike", .mallet, "dressing stone for \(name)")) : aloft(X * 0.60, roofing ? job("Upright", nil, roofWork) : job("Upright", nil, kind == .frame ? "bolting on a panel" : "raising the scaffold"))
            case last: return boss
            case 5: return carry(A, SIMD2(X * 0.45, Z + 1.75), job("WalkCarry", nil, roofing ? thatched ? "carrying straw for the roof" : "carrying tiles" : "carrying \(heavy)", load: roofing && thatched ? .sheaf : masonry ? bricks : .firewood), empty, 0.15)
            case 6: return kind == .frame && frame(p) > 4 ? Hand(x: X * 0.45, z: Z - 1.6, up: floorf(frame(p) / 3.3) * 3.3, yaw: 2.4, act: job("Strike", .hammer, "knocking the formwork together")) : carry(C, SIMD2(-X * 0.5, Z + 1.75), job("WalkPush", nil, "wheeling mortar", load: .barrow, color: rgb(0.45, 0.42, 0.37)), empty, 0.55)
            default: return kind == .frame && frame(p) > 4 ? Hand(x: -X * 0.5 + Float(j - 7) * 2.2, z: Z - 2.4, up: floorf(frame(p) / 3.3) * 3.3, yaw: 0.6, act: job("Gather", nil, "tying the steel for the next floor")) : carry(A, SIMD2(-X * 0.1, Z + 1.75), job("WalkCarry", nil, "carrying \(heavy)", load: masonry ? bricks : .firewood), empty, 0.75)
            }
        }

        // MARK: What moves, and what it sounds like

        /// The turning parts of a tower crane, and the digger in the pit.
        func machines(_ p: Float, time t: Float, working: Bool) -> [(CityProp, CityPropInstance)] {
            var out: [(CityProp, CityPropInstance)] = []; func add(_ k: CityProp, _ q: V, _ turn: Float, _ tilt: Float = 0, _ col: SIMD3<Float> = rgb(0.56, 0.36, 0.03)) { let g = at(q.x, q.z), a = yaw + turn; out.append((k, CityPropInstance(posScale: SIMD4(g.x, y + q.y * cityMetre, g.y, cityMetre), rot: SIMD4(cosf(a), sinf(a), sinf(tilt), 0), color: SIMD4(col, 1)))) }
            let w0 = working ? t : 0; if let m = mast, p > 0.16, p < 0.93 { let a = 1.3 * sinf(w0 * 0.055 + Float(seed % 7)) + 0.6 * sinf(w0 * 0.021); add(.craneTop, m, a); let r: Float = 15 + 7 * sinf(w0 * 0.043 + 2), low = max(frame(p), walls(p)) + 3.2, drop = m.y - low, k = 0.5 + 0.5 * sinf(w0 * 0.07), y = low + (drop - 2.5) * k * k; add(.craneHook, V(m.x + sinf(a) * r, y, m.z + cosf(a) * r), a); var h = y + 2.2; while h < m.y { add(.craneRope, V(m.x + sinf(a) * r, h, m.z + cosf(a) * r), a); h += 2 } }
            if era >= 10, kind != .hut, p > 0.03, p < 0.17 { add(.digger, V(-w * 0.12, land(-w * 0.12, -d * 0.1) + 0.05, -d * 0.1), 0.9 * sinf(w0 * 0.24 + 1)) }
            return out
        }
        func noise(_ p: Float, working: Bool) -> Noise {
            var n = Noise(id: id, pos: SIMD3(pos.x, y, pos.y), height: max(1, deck(p)), beds: [], shots: []); guard working else { return n }; let m = era >= 10
            if kind == .hut || kind == .stones || kind == .pyramid { n.shots = [("axe", 8, 0.16), ("grunt", kind == .hut ? 1 : 9, 0.24), ("woodcreak", 7, 0.20), ("stone", kind == .hut ? 1 : 7, 0.30)]; return n }
            if p < 0.2 { if m { n.beds.append(("dozer", 0.30)) }; n.shots = [("dig", 16, 0.18), ("shovel", 10, 0.18), ("stone", 5, 0.20)] }
            else if p < 0.9 { n.shots = [("hammer", 26, 0.28), ("plank", 9, 0.24), ("stone", masonry ? 7 : 1, 0.20), ("filing", 9, 0.14), ("grunt", 1.5, 0.14)]; if m { n.beds.append(("buildsite", 0.24)); if kind == .frame { n.beds.append(("crane", 0.22)); n.beds.append((p < 0.5 ? "jackhammer" : "powersaw", 0.10)) } else { n.beds.append(("powersaw", 0.08)) }; n.shots.append(("clank", 9, 0.28)) } else if era == 9 { n.beds.append(("buildsite", 0.12)); if top > 15 { n.beds.append(("rivets", 0.14)) } } else if top > 9 { n.shots.append(("woodcreak", 9, 0.28)); n.shots.append(("ratchet", 2, 0.22)) } }
            else { n.shots = [("plank", 9, 0.24), ("hammer", 7, 0.22), ("filing", 8, 0.14)] }
            return n
        }
    }
}
