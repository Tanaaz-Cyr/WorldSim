import Foundation

/// The rivers of a world as a network that water runs down, cell by cell, from the hills to the sea.
struct Drainage {
    /// River cells on the routing grid, those upstream first, and for each the place in this list of the one it runs into (-1: the sea).
    var cells: [Int32] = [], down: [Int32] = []
    /// Which land drains into which river cell: cell of the simulation grid, place in the list, and how much land.
    var from: [Int32] = [], into: [Int32] = [], land: [Float] = []
    /// Routing cells on and beside a river, and the river cell each takes its water level from.
    var beside: [Int32] = [], river: [Int32] = []
    /// Nearness to a river on the fine map: 255 in the channel, fading to 0 as far as its greatest flood reaches.
    var near: [UInt8] = []
}

/// Snow on the ground, and the water it turns into. It piles up where it falls in the cold, melts by the warmth of each
/// day, soaks into the streams and travels down the rivers; so a river is in flood when its mountains thaw, and the
/// flood reaches the sea weeks later. Worked out for four heights in every cell, so that peaks stay white over green valleys.
struct SnowCover {
    static let bands = 4, lapse: Float = 6.5           // a band every 1,000 m; degrees lost from one to the next
    static let deepest: Float = 600                    // mm of water; what falls on top of that leaves as ice
    private static let melting: Float = 6              // mm a day for each degree above freezing
    private static let soak: Float = 3, hop: Float = 0.35      // days in the ground; days from one river cell to the next
    /// Snow as mm of water, band after band.
    private(set) var depth: [Float]
    private var ground: [Float], store: [Float]
    /// Meltwater in every river cell against what the river carries over the year on average.
    private(set) var flow: [Float]
    private let net: Drainage, land: [Int32], n: Int, usual: [Float], shore: [(to: Int, from: Int)], height: [Float]
    private var melt: [Float]

    /// `runoff`: mm a day that leave each cell on average over the year.
    init(w: Int, h: Int, ocean: [Float], elevation: [Float], runoff: [Float], net: Drainage) {
        n = w * h; self.net = net; height = elevation.map { min(max($0, 0), 1) * Float(Self.bands - 1) }
        land = (0..<n).filter { ocean[$0] < 0.5 }.map { Int32($0) }
        depth = [Float](repeating: 0, count: n * Self.bands); ground = [Float](repeating: 0, count: n); melt = ground
        store = [Float](repeating: 0, count: net.cells.count); flow = store
        var usual = store; for k in net.from.indices { usual[Int(net.into[k])] += net.land[k] * runoff[Int(net.from[k])] }
        for k in usual.indices where net.down[k] >= 0 { usual[Int(net.down[k])] += usual[k] }; self.usual = usual.map { max($0, 0.05) }
        // The sea beside the land takes the land's snow, so that it does not thin out towards the shore.
        var known = ocean.map { $0 < 0.5 }, shore: [(to: Int, from: Int)] = []
        for _ in 0..<2 { let was = known; for r in 0..<h { for c in 0..<w where !was[r * w + c] {
            for (dr, dc) in [(0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)] where r + dr >= 0 && r + dr < h {
                let j = (r + dr) * w + (c + dc + w) % w; if was[j] { shore.append((r * w + c, j)); known[r * w + c] = true; break } } } } }
        self.shore = shore
    }

    /// Lets some days pass. `temp`: of each cell at its own height; `fall`: rain or snow, mm a day; `swing`: how far the
    /// temperature strays from the one given within that time, for it thaws on a mild afternoon even if the day is cold.
    mutating func pass(days dt: Float, swing: Float, temp: [Float], fall: [Float]) {
        guard dt > 0 else { return }; let n = n, top = Self.bands - 1, out = dt / (Self.soak + dt)
        depth.withUnsafeMutableBufferPointer { d in temp.withUnsafeBufferPointer { t in fall.withUnsafeBufferPointer { f in
            for q in land {
                let i = Int(q), at = height[i], sea = t[i] + at * Self.lapse, low = min(Int(at), top - 1), part = at - Float(low); var water: Float = 0
                for b in 0...top {
                    let c = sea - Float(b) * Self.lapse, warm = c <= -swing ? 0 : c >= swing ? c : (c + swing) * (c + swing) / (4 * swing)
                    let was = d[b * n + i], snow = f[i] * min(1, max(0, (2 - c) / 3)) * dt
                    if was <= 0 && snow <= 0 { continue }
                    let left = max(0, was + snow - Self.melting * warm * dt); d[b * n + i] = min(left, Self.deepest)
                    // The rivers get the thaw of the cell's own height, and some of the slopes above it.
                    let share = (b == low ? 1 - part : b == low + 1 ? part : 0) * 0.7 + (b == min(low + 1, top) ? 0.3 : 0); water += (was + snow - left) * share
                }
                ground[i] += water; melt[i] = ground[i] * out; ground[i] -= melt[i]
            }
        } } }
        for k in net.from.indices { store[Int(net.into[k])] += net.land[k] * melt[Int(net.from[k])] }
        let go = dt / (Self.hop + dt)
        for k in store.indices { let off = store[k] * go; store[k] -= off; flow[k] = off / dt / usual[k]; let j = net.down[k]; if j >= 0 { store[Int(j)] += off } }
    }

    /// All water in the snow, the ground and the rivers of the land (to check that none is lost).
    var held: Double { zip(net.from, net.land).reduce(0) { $0 + Double(ground[Int($1.0)] * $1.1) } + store.reduce(0) { $0 + Double($1) } }
    /// Snow at the cell's own height, mm of water.
    func lying(_ i: Int) -> Float { let low = min(Int(height[i]), Self.bands - 2), p = height[i] - Float(low); return depth[low * n + i] * (1 - p) + depth[(low + 1) * n + i] * p }

    /// For the globe: the four bands as four colours (square root, 400 mm at most), and the level of the meltwater beside every river.
    func draw(snow: inout [UInt8], water: inout [UInt8], waterCells: Int) {
        if snow.count != n * 4 { snow = [UInt8](repeating: 0, count: n * 4) }; if water.count != waterCells { water = [UInt8](repeating: 0, count: waterCells) }
        for q in land { let i = Int(q); for b in 0..<Self.bands { snow[i * 4 + b] = UInt8(sqrtf(min(depth[b * n + i], 400) / 400) * 255 + 0.5) } }
        for s in shore { for b in 0..<4 { snow[s.to * 4 + b] = snow[s.from * 4 + b] } }
        let level = flow.map { UInt8((1 - expf(-$0 / 3.5)) * 255 + 0.5) }
        for k in net.beside.indices { water[Int(net.beside[k])] = level[Int(net.river[k])] }
    }

    // Saved with the world.
    var saved: Data { var d = Data(); (depth + ground).map { Float16($0) }.withUnsafeBytes { d.append(contentsOf: $0) }; (store + flow).withUnsafeBytes { d.append(contentsOf: $0) }; return d }
    mutating func restore(_ d: Data) -> Bool {
        let a = depth.count + ground.count, b = store.count * 2; guard d.count == a * 2 + b * 4 else { return false }
        var half = [Float16](repeating: 0, count: a), full = [Float](repeating: 0, count: b)
        half.withUnsafeMutableBytes { _ = d.copyBytes(to: $0, from: d.startIndex..<d.startIndex + a * 2) }; full.withUnsafeMutableBytes { _ = d.copyBytes(to: $0, from: d.startIndex + a * 2..<d.endIndex) }
        guard half.allSatisfy({ $0.isFinite }), full.allSatisfy({ $0.isFinite }) else { return false }
        depth = half[0..<depth.count].map { Float($0) }; ground = half[depth.count...].map { Float($0) }; store = Array(full[0..<store.count]); flow = Array(full[store.count...]); return true
    }
}
