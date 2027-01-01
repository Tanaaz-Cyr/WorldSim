import Foundation
import Metal
import simd

/// The cars, lorries, buses and aircraft of `vehicles.bin` (made by scripts/assets/vehicles): true to size in metres, the front
/// along +z and the wheels on y = 0, each in three grades of detail.
final class CityFleet {
    struct Grade { let verts: Int, count: Int, parts: [SIMD4<Float>], lo: SIMD3<Float>, step: Float, hi: SIMD3<Float>, v: Range<Int>, i: Range<Int> }
    final class Mesh { let v: MTLBuffer, i: MTLBuffer, parts: [SIMD4<Float>], count: Int, place: SIMD4<Float>; init(_ v: MTLBuffer, _ i: MTLBuffer, _ g: Grade) { self.v = v; self.i = i; parts = g.parts; count = g.count; place = SIMD4(g.lo, g.step) } }
    static let shared = CityFleet()
    private let data: Data
    /// Colour and material of every look used: (material, r, g, b), and its glow.
    private(set) var looks: [SIMD4<Float>] = []
    private var grades: [[Grade]] = Array(repeating: [], count: CityProp.allCases.count), ready: [Int: Mesh] = [:]

    private init() {
        data = (try? Data(contentsOf: CityMaterials.root.appendingPathComponent("vehicles.bin"), options: .mappedIfSafe)) ?? Data()
        guard data.count > 12, data.prefix(4) == Data("WSVH".utf8) else { return }
        var at = 4; func int() -> Int { defer { at += 4 }; return Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at, as: UInt32.self) }) }; func num() -> Float { defer { at += 4 }; return data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at, as: Float.self) } }
        let n = int(), m = int(), kinds = Dictionary(uniqueKeysWithValues: CityProp.allCases.map { ("\($0)", $0.rawValue) })
        for _ in 0..<n { let mat = num(), c = SIMD3(num(), num(), num()), a = num(); looks += [SIMD4(c, a), SIMD4(mat, 0, 0, 0)] }
        for _ in 0..<m { let len = int(), lods = int(), name = String(decoding: data[at..<(at + len)], as: UTF8.self); at += len; var g: [Grade] = []
            for _ in 0..<lods { let verts = int(), count = int(), parts = int(), lo = SIMD3(num(), num(), num()), step = num(), hi = SIMD3(num(), num(), num()), a = int(), b = int(), p = (0..<parts).map { _ in SIMD4(num(), num(), num(), num()) }; g.append(Grade(verts: verts, count: count, parts: p, lo: lo, step: step, hi: hi, v: at..<(at + a), i: (at + a)..<(at + a + b))); at += a + b }
            if let k = kinds[name] { grades[k] = g } }
    }
    func has(_ k: Int) -> Bool { !grades[k].isEmpty }
    static func has(_ k: CityProp) -> Bool { shared.has(k.rawValue) }
    /// Width, height and length in metres.
    func size(_ k: CityProp) -> SIMD3<Float> { guard let g = grades[k.rawValue].first else { return SIMD3(2, 1.6, 4.5) }; return SIMD3(g.hi.x - g.lo.x, g.hi.y, g.hi.z - g.lo.z) }

    private func inflate(_ r: Range<Int>) -> [UInt8] { let z = data[(r.lowerBound + 2)..<(r.upperBound - 4)]; return [UInt8]((try? (Data(z) as NSData).decompressed(using: .zlib) as Data) ?? Data()) }
    /// A model in one grade of detail, unpacked the first time it is asked for.
    func mesh(_ k: Int, _ lod: Int, _ device: MTLDevice) -> Mesh? {
        let key = k * 4 + lod; if let m = ready[key] { return m }; guard grades[k].indices.contains(lod) else { return nil }
        let g = grades[k][lod], a = inflate(g.v), b = inflate(g.i), n = g.verts, c = g.count; guard a.count == n * 11, b.count == c * 4, let vb = device.makeBuffer(length: n * 12), let ib = device.makeBuffer(length: c * 4) else { return nil }
        let v = vb.contents().assumingMemoryBound(to: UInt8.self), i = ib.contents().assumingMemoryBound(to: UInt32.self)
        a.withUnsafeBufferPointer { a in for q in 0..<n { let o = q * 12; for j in 0..<6 { v[o + j] = a[q * 6 + j] }; v[o + 6] = a[n * 6 + q]; v[o + 7] = a[n * 7 + q]; for j in 0..<3 { v[o + 8 + j] = a[n * 8 + q * 3 + j] }; v[o + 11] = 0 } }
        b.withUnsafeBufferPointer { b in var was: UInt32 = 0; for q in 0..<c { let d = UInt32(b[q]) | UInt32(b[c + q]) << 8 | UInt32(b[2 * c + q]) << 16 | UInt32(b[3 * c + q]) << 24; was = was &+ d; i[q] = was } }
        let m = Mesh(vb, ib, g); ready[key] = m; return m
    }
    /// How finely to draw a vehicle of the given length seen from `gone` away (world units).
    static func grade(_ size: Float, _ gone: Float) -> Int { gone < size * 5 ? 0 : gone < size * 22 ? 1 : 2 }

    // MARK: Which is about, and when

    private static func pick(_ l: [(CityProp, Int)], _ h: UInt64) -> CityProp { var q = Int(h % UInt64(l.reduce(0) { $0 + $1.1 })); for (k, n) in l { if q < n { return k }; q -= n }; return l[0].0 }
    private static let early: [(CityProp, Int)] = [(.firstCar, 5), (.tourer, 5), (.oldCoupe, 1)]
    private static let thirties: [(CityProp, Int)] = [(.oldCar, 6), (.oldCoupe, 4), (.oldLimo, 2), (.tourer, 2), (.firstCar, 1)]
    private static let fifties: [(CityProp, Int)] = [(.cruiser, 4), (.finned, 4), (.beetle, 4), (.bubble, 3), (.mini, 3), (.sixties, 4), (.roadster, 2), (.wagon50, 3), (.oldCar, 1)]
    private static let seventies: [(CityProp, Int)] = [(.sixties, 5), (.eighties, 7), (.beetle, 3), (.mini, 3), (.bubble, 1), (.roadster, 1), (.compact, 4), (.estate, 2), (.hatch, 3), (.offroad, 1), (.cruiser, 1)]
    private static let today: [(CityProp, Int)] = [(.saloon, 7), (.compact, 7), (.hatch, 8), (.city, 6), (.estate, 4), (.crossover, 8), (.suv, 6), (.offroad, 2), (.minivan, 4), (.coupe, 3), (.sports, 2), (.supercar, 1), (.limousine, 3), (.electric, 5), (.pickup, 3), (.eighties, 2), (.roadster, 1), (.beetle, 1)]
    private static let tomorrow: [(CityProp, Int)] = [(.electric, 9), (.pod, 9), (.city, 4), (.crossover, 4), (.suv, 3), (.hatch, 3), (.saloon, 3), (.supercar, 2), (.limousine, 2), (.minivan, 2)]
    /// A private car of its time, as it stands at the kerb.
    static func car(_ dev: Double, _ h: UInt64) -> CityProp { pick(dev < 10.25 ? early : dev < 10.85 ? thirties : dev < 11.35 ? fifties : dev < 11.8 ? seventies : dev < 13 ? today : tomorrow, h) }
    /// What drives by; the big ones keep to the wide streets.
    static func traffic(_ dev: Double, wide: Bool, _ h: UInt64) -> CityProp {
        let r = Int((h >> 20) % 100), q = h >> 32
        if dev < 10.85 { return r < 10 ? .oldVan : r < 18 ? .oldLorry : r < 25 && wide && dev >= 10.1 ? .oldBus : car(dev, q) }
        if r < 7 { return .van }; if r < 11 { return .panelvan }; if r < 15 { return dev >= 11.35 ? .taxi : .oldVan }; if r < 17 { return dev >= 11.35 ? .police : car(dev, q) }; if r < 18 { return .ambulance }; if r < 19 { return .minibus }
        if wide { if r < 30 { return pick(dev < 11.35 ? [(.oldBus, 2), (.bus, 2), (.doubledecker, 1)] : [(.bus, 5), (.bendybus, 2), (.doubledecker, 3), (.coach, 2)], q) }; if r < 43 { return pick([(.boxlorry, 5), (.tipper, 2), (.mixer, 1), (.dustcart, 2), (.tanker, 1), (.artic, 1), (.container, 1), (.fireengine, 1)], q) } }
        return car(dev, q)
    }
    private static let bright = [rgb(0.46, 0.02, 0.016), rgb(0.02, 0.10, 0.34), rgb(0.04, 0.22, 0.12), rgb(0.50, 0.20, 0.02), rgb(0.03, 0.24, 0.34), rgb(0.55, 0.38, 0.03), rgb(0.22, 0.03, 0.10)]
    private static let old = [rgb(0.014, 0.014, 0.015), rgb(0.014, 0.014, 0.015), rgb(0.10, 0.012, 0.012), rgb(0.012, 0.035, 0.07), rgb(0.02, 0.05, 0.03), rgb(0.16, 0.12, 0.07), rgb(0.07, 0.07, 0.075)]
    private static let pastel = [rgb(0.30, 0.52, 0.50), rgb(0.58, 0.55, 0.44), rgb(0.46, 0.05, 0.04), rgb(0.22, 0.38, 0.52), rgb(0.03, 0.03, 0.032), rgb(0.55, 0.30, 0.26), rgb(0.30, 0.42, 0.24), rgb(0.60, 0.50, 0.20), rgb(0.04, 0.09, 0.20)]
    private static let modern = [rgb(0.58, 0.59, 0.60), rgb(0.60, 0.60, 0.59), rgb(0.018, 0.018, 0.02), rgb(0.02, 0.02, 0.022), rgb(0.30, 0.31, 0.32), rgb(0.10, 0.105, 0.11), rgb(0.33, 0.015, 0.012), rgb(0.015, 0.05, 0.19), rgb(0.04, 0.12, 0.26), rgb(0.03, 0.07, 0.05), rgb(0.24, 0.20, 0.15), rgb(0.42, 0.10, 0.015)]
    static let liveries = [rgb(0.40, 0.012, 0.016), rgb(0.01, 0.03, 0.16), rgb(0.02, 0.18, 0.44), rgb(0.01, 0.20, 0.17), rgb(0.02, 0.17, 0.05), rgb(0.55, 0.17, 0.01), rgb(0.17, 0.03, 0.22), rgb(0.55, 0.36, 0.03), rgb(0.22, 0.01, 0.04), rgb(0.02, 0.02, 0.025), rgb(0.01, 0.30, 0.42), rgb(0.48, 0.02, 0.18)]
    static func paint(_ k: CityProp, _ h: UInt64) -> SIMD3<Float> {
        func of(_ l: [SIMD3<Float>]) -> SIMD3<Float> { l[Int(h % UInt64(l.count))] }
        switch k {
        case .firstCar, .tourer, .oldCar, .oldCoupe, .oldLimo: return of(old)
        case .oldVan, .oldLorry, .oldBus: return of([rgb(0.05, 0.10, 0.06), rgb(0.20, 0.03, 0.02), rgb(0.03, 0.07, 0.17), rgb(0.28, 0.20, 0.07)])
        case .finned, .cruiser, .beetle, .bubble, .mini, .roadster, .wagon50, .sixties: return of(pastel)
        case .taxi: return rgb(0.62, 0.36, 0.01)
        case .police, .ambulance: return rgb(0.62, 0.63, 0.64)
        case .fireengine: return rgb(0.42, 0.012, 0.008)
        case .van, .panelvan, .minibus: return h % 5 < 3 ? rgb(0.60, 0.60, 0.59) : of(modern + bright)
        case .bus, .bendybus, .doubledecker, .coach, .boxlorry, .artic, .container, .mixer, .tanker: return of(bright)
        case .tipper: return of([rgb(0.55, 0.30, 0.02), rgb(0.42, 0.05, 0.02), rgb(0.05, 0.18, 0.10)])
        case .dustcart: return of([rgb(0.10, 0.28, 0.06), rgb(0.55, 0.26, 0.02), rgb(0.50, 0.51, 0.50)])
        case .sports, .supercar, .coupe: return h % 3 == 0 ? of(modern) : of([rgb(0.45, 0.012, 0.01), rgb(0.60, 0.36, 0.01), rgb(0.55, 0.14, 0.01), rgb(0.02, 0.14, 0.42), rgb(0.02, 0.02, 0.022), rgb(0.60, 0.60, 0.60), rgb(0.10, 0.28, 0.03)])
        default: return of(modern) }
    }

    /// The aircraft a stand receives: every turn of the timetable brings another. Wide ones only at every other stand.
    static func airliner(_ dev: Double, big: Bool, _ h: UInt64) -> CityProp {
        if dev < 10.5 { return pick(big ? [(.trimotor, 3), (.twinprop, 3), (.biplane, 1)] : [(.biplane, 4), (.twinprop, 2), (.trimotor, 2)], h) }
        if dev < 11.1 { return pick(big ? [(.propliner, 5), (.firstjet, 2)] : [(.twinprop, 4), (.propliner, 2), (.trimotor, 1)], h) }
        if dev < 11.7 { return pick(big ? [(.firstjet, 4), (.jumbo, 3), (.freighter, 1), (.supersonic, 1), (.propliner, 1)] : [(.trijet, 4), (.narrowshort, 2), (.turboprop, 2), (.twinprop, 1)], h) }
        if dev < 13 { return pick(big ? [(.widebody, 5), (.widelong, 4), (.jumbo, 2), (.superjumbo, 2), (.quadjet, 2), (.freighter, 1), (.supersonic, 1)] : [(.narrowbody, 5), (.narrowlong, 4), (.narrowshort, 3), (.regional, 3), (.turboprop, 2), (.trijet, 1)], h) }
        return pick(big ? [(.blendedwing, 5), (.widelong, 3), (.supersonic, 2), (.widebody, 2), (.superjumbo, 1)] : [(.narrowlong, 4), (.narrowbody, 3), (.regional, 2), (.supersonic, 1)], h)
    }
    /// Small and freight aircraft left standing on the quiet apron.
    static func resting(_ dev: Double) -> [CityProp] { dev < 10.5 ? [.biplane, .lightplane, .biplane, .twinprop] : dev < 11.1 ? [.lightplane, .twinprop, .lightplane, .propliner] : dev < 11.7 ? [.lightplane, .executive, .turboprop, .firstjet] : [.executive, .lightplane, .executive, .freighter] }
    static func mix(_ a: Int, _ b: Int, _ c: Int = 0) -> UInt64 { var r = SplitMix64(seed: UInt64(truncatingIfNeeded: a &* 7_368_787 &+ b &* 15_485_863 &+ c &* 32_452_843)); _ = r.next(); return r.next() }
}
