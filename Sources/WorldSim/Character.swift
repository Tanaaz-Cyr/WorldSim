import Foundation
import Metal
import MetalKit
import simd
import ImageIO
import CoreGraphics

// MARK: - Runtime character data (real Blender-exported rigged humanoids)

/// Interleaved vertex layout expected by the Metal character shaders.
struct CharacterVertex {
    var pos: SIMD4<Float>
    var normal: SIMD4<Float>
    var uvMat: SIMD4<Float>
    var joints: SIMD4<Float>
    var weights: SIMD4<Float>
}

/// Per-character GPU instance: world transform, tint and joint-palette offset.
struct CharacterInstanceGPU {
    var model: simd_float4x4
    var skinTint: SIMD4<Float>
    var hairTint: SIMD4<Float>
    var clothTint: SIMD4<Float>
    var jointInfo: SIMD4<Float>
}

struct CharacterMaterialSource {
    var imageData: Data?
    var baseColor: SIMD4<Float>
    /// 0 skin/eyes/lips, 1 hair, 2 cloth/boots/belt/car body, 3 untinted glass/light/tire/trim.
    var kind: Float = 2
}

struct CharacterChannelData {
    var path: Int          // 0 translation, 1 rotation, 2 scale
    var times: [Float]
    var values: [SIMD4<Float>]
}

final class CharacterAnimationData {
    let name: String
    let duration: Float
    let channelsByNode: [Int: [CharacterChannelData]]
    init(name: String, duration: Float, channelsByNode: [Int: [CharacterChannelData]]) {
        self.name = name; self.duration = duration; self.channelsByNode = channelsByNode
    }
}

struct CharacterNodeInfo {
    var name: String
    var parent: Int?
    var translation: SIMD3<Float>
    var rotation: SIMD4<Float>   // xyzw
    var scale: SIMD3<Float>
    var children: [Int]
}

struct CharacterPrimitiveData {
    var vertices: [CharacterVertex]
    var indices: [UInt32]
    var material: Int
}

/// Parsed GLB glTF 2.0 skinned character (mesh, skin, textures, skeleton and
/// named animations). The same exported GLB is also compatible with Blender,
/// Unity and Unreal; WorldSim plays it directly and in real time.
final class CharacterAsset {
    let name: String
    let height: Float
    let length: Float
    let primitives: [CharacterPrimitiveData]
    let materials: [CharacterMaterialSource]
    let nodes: [CharacterNodeInfo]
    let nodeOrder: [Int]
    let jointNodes: [Int]
    let inverseBind: [simd_float4x4]
    let meshNode: Int
    let animations: [String: CharacterAnimationData]
    private let restLocal: [simd_float4x4]

    init(name: String, height: Float, length: Float = 1.0, primitives: [CharacterPrimitiveData], materials: [CharacterMaterialSource],
         nodes: [CharacterNodeInfo], nodeOrder: [Int], jointNodes: [Int], inverseBind: [simd_float4x4],
         meshNode: Int, animations: [String: CharacterAnimationData]) {
        self.name = name; self.height = max(height, 0.1); self.length = max(length, 0.1); self.primitives = primitives; self.materials = materials
        self.nodes = nodes; self.nodeOrder = nodeOrder; self.jointNodes = jointNodes
        self.inverseBind = inverseBind; self.meshNode = meshNode; self.animations = animations
        self.restLocal = nodes.map { n in
            CharacterAsset.localMatrix(translation: n.translation, rotation: n.rotation, scale: n.scale)
        }
    }

    // MARK: glTF math helpers

    static func localMatrix(translation t: SIMD3<Float>, rotation qv: SIMD4<Float>, scale s: SIMD3<Float>) -> simd_float4x4 {
        let x = qv.x, y = qv.y, z = qv.z, w = qv.w
        let c0 = SIMD3<Float>(1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y))
        let c1 = SIMD3<Float>(2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x))
        let c2 = SIMD3<Float>(2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y))
        return simd_float4x4(columns: (
            SIMD4<Float>(c0.x * s.x, c0.y * s.x, c0.z * s.x, 0),
            SIMD4<Float>(c1.x * s.y, c1.y * s.y, c1.z * s.y, 0),
            SIMD4<Float>(c2.x * s.z, c2.y * s.z, c2.z * s.z, 0),
            SIMD4<Float>(t.x, t.y, t.z, 1)
        ))
    }

    private static func sample(_ ch: CharacterChannelData, _ time: Float) -> SIMD4<Float> {
        let n = ch.times.count
        guard n > 0 else { return SIMD4<Float>(0, 0, 0, ch.path == 1 ? 1 : 0) }
        if time <= ch.times[0] { return ch.values[0] }
        if time >= ch.times[n - 1] { return ch.values[n - 1] }
        var lo = 0, hi = n - 1
        while lo + 1 < hi {
            let mid = (lo + hi) / 2
            if ch.times[mid] <= time { lo = mid } else { hi = mid }
        }
        let t0 = ch.times[lo], t1 = ch.times[hi]
        let denom = max(t1 - t0, 0.00001)
        let f = min(max((time - t0) / denom, 0), 1)
        let a = ch.values[min(lo, ch.values.count - 1)]
        let b = ch.values[min(hi, ch.values.count - 1)]
        if ch.path == 1 {
            let qa = simd_quatf(ix: a.x, iy: a.y, iz: a.z, r: a.w)
            let qb = simd_quatf(ix: b.x, iy: b.y, iz: b.z, r: b.w)
            let q = simd_slerp(qa, qb, f)
            return SIMD4<Float>(q.imag.x, q.imag.y, q.imag.z, q.real)
        }
        return a + (b - a) * f
    }

    func jointMatrices(animationName requested: String, time rawTime: Float) -> [simd_float4x4] {
        let anim = animations[requested] ?? animations["Idle"] ?? animations.values.first
        var local = restLocal
        if let anim = anim {
            let dur = max(anim.duration, 0.0001)
            var t = rawTime.truncatingRemainder(dividingBy: dur)
            if t < 0 { t += dur }
            for (node, channels) in anim.channelsByNode where node >= 0 && node < nodes.count && !channels.isEmpty {
                var tr = nodes[node].translation
                var rot = nodes[node].rotation
                var sc = nodes[node].scale
                for ch in channels {
                    let v = CharacterAsset.sample(ch, t)
                    switch ch.path {
                    case 0: tr = SIMD3<Float>(v.x, v.y, v.z)
                    case 1: rot = v
                    default: sc = SIMD3<Float>(v.x, v.y, v.z)
                    }
                }
                local[node] = CharacterAsset.localMatrix(translation: tr, rotation: rot, scale: sc)
            }
        }
        var global = [simd_float4x4](repeating: matrix_identity_float4x4, count: nodes.count)
        for n in nodeOrder {
            if let p = nodes[n].parent, p >= 0, p < nodes.count {
                global[n] = global[p] * local[n]
            } else {
                global[n] = local[n]
            }
        }
        let meshInv = (meshNode >= 0 && meshNode < global.count) ? simd_inverse(global[meshNode]) : matrix_identity_float4x4
        var out = [simd_float4x4](repeating: matrix_identity_float4x4, count: jointNodes.count)
        for k in 0..<jointNodes.count {
            let jn = jointNodes[k]
            let g = (jn >= 0 && jn < global.count) ? global[jn] : matrix_identity_float4x4
            out[k] = meshInv * g * inverseBind[min(k, inverseBind.count - 1)]
        }
        return out
    }

    // MARK: GLB loading

    static func resourceURL(named name: String, ext: String = "glb") -> URL? {
        if let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Characters") { return u }
        if let u = Bundle.main.url(forResource: name, withExtension: ext) { return u }
        let this = URL(fileURLWithPath: #filePath)
        let root = this.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cand = root.appendingPathComponent("Resources/Characters/\(name).\(ext)")
        if FileManager.default.fileExists(atPath: cand.path) { return cand }
        return nil
    }

    static func load(named name: String) -> CharacterAsset? {
        guard let url = resourceURL(named: name) else { return nil }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return parseGLB(data: data, name: name)
    }

    private static func parseGLB(data: Data, name: String) -> CharacterAsset? {
        guard data.count >= 20 else { return nil }
        func rd32(_ off: Int) -> UInt32 {
            data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: off, as: UInt32.self) }.littleEndian
        }
        let magic = rd32(0)
        guard magic == 0x46546C67 else { return nil } // "glTF"
        let total = Int(rd32(8))
        guard total <= data.count else { return nil }
        var off = 12
        var jsonData: Data?
        var binData: Data?
        while off + 8 <= total {
            let len = Int(rd32(off))
            let type = rd32(off + 4)
            off += 8
            guard off + len <= total else { break }
            let chunk = data.subdata(in: off..<(off + len))
            if type == 0x4E4F534A { jsonData = chunk }
            else if type == 0x004E4942 { binData = chunk }
            off += len
        }
        guard let jd = jsonData, let bin = binData,
              let root = try? JSONSerialization.jsonObject(with: jd) as? [String: Any] else { return nil }
        let accessors = root["accessors"] as? [[String: Any]] ?? []
        let bufferViews = root["bufferViews"] as? [[String: Any]] ?? []
        let nodesJSON = root["nodes"] as? [[String: Any]] ?? []

        func componentSize(_ ct: Int) -> Int {
            switch ct { case 5120, 5121: return 1; case 5122, 5123: return 2; case 5125, 5126: return 4; default: return 4 }
        }
        func components(_ type: String) -> Int {
            switch type { case "SCALAR": return 1; case "VEC2": return 2; case "VEC3": return 3; case "VEC4": return 4; case "MAT4": return 16; default: return 1 }
        }
        func vInt(_ v: Any?) -> Int? {
            if let i = v as? Int { return i }
            if let d = v as? Double { return Int(d) }
            if let n = v as? NSNumber { return n.intValue }
            return nil
        }
        struct Acc { var bv: Int; var byteOffset: Int; var ct: Int; var count: Int; var comps: Int; var normalized: Bool; var stride: Int; var base: Int }
        func accInfo(_ idx: Int) -> Acc? {
            guard idx >= 0, idx < accessors.count else { return nil }
            let a = accessors[idx]
            guard let bvIdx = a["bufferView"] as? Int, bvIdx >= 0, bvIdx < bufferViews.count else { return nil }
            let bv = bufferViews[bvIdx]
            let ct = a["componentType"] as? Int ?? 5126
            let type = a["type"] as? String ?? "SCALAR"
            let comps = components(type)
            let count = a["count"] as? Int ?? 0
            let bvOff = bv["byteOffset"] as? Int ?? 0
            let accOff = a["byteOffset"] as? Int ?? 0
            let cSize = componentSize(ct)
            let stride = vInt(bv["byteStride"]) ?? (cSize * comps)
            let norm = (a["normalized"] as? Bool) ?? false
            return Acc(bv: bvIdx, byteOffset: bvOff + accOff, ct: ct, count: count, comps: comps, normalized: norm, stride: max(stride, cSize * comps), base: 0)
        }
        func f32(_ offset: Int) -> Float {
            Float(bitPattern: bin.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }.littleEndian)
        }
        func readUInt16(_ offset: Int) -> UInt16 {
            bin.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self) }.littleEndian
        }
        func readUInt8(_ offset: Int) -> UInt8 { bin[offset] }
        func readUInt32(_ offset: Int) -> UInt32 {
            bin.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }.littleEndian
        }
        func readFloats(_ idx: Int, comps expected: Int) -> [Float]? {
            guard let a = accInfo(idx) else { return nil }
            let c = max(expected, a.comps)
            var out = [Float](repeating: 0, count: a.count * c)
            for i in 0..<a.count {
                let row = a.byteOffset + i * a.stride
                for k in 0..<c where k < a.comps {
                    guard row + k * 4 + 4 <= bin.count else { return nil }
                    out[i * c + k] = f32(row + k * 4)
                }
            }
            return out
        }
        func readScalarFloats(_ idx: Int) -> [Float]? {
            guard let a = accInfo(idx) else { return nil }
            var out = [Float](repeating: 0, count: a.count)
            for i in 0..<a.count {
                let off = a.byteOffset + i * a.stride
                guard off + 4 <= bin.count else { return nil }
                out[i] = f32(off)
            }
            return out
        }
        func readUInts(_ idx: Int) -> [UInt32]? {
            guard let a = accInfo(idx) else { return nil }
            var out = [UInt32](repeating: 0, count: a.count)
            let sz = componentSize(a.ct)
            for i in 0..<a.count {
                let off = a.byteOffset + i * a.stride
                guard off + sz <= bin.count else { return nil }
                switch a.ct {
                case 5121: out[i] = UInt32(readUInt8(off))
                case 5123: out[i] = UInt32(readUInt16(off))
                case 5125: out[i] = readUInt32(off)
                default: out[i] = UInt32(max(0, f32(off)))
                }
            }
            return out
        }
        func readJointVec4(_ idx: Int) -> [SIMD4<Float>]? {
            guard let a = accInfo(idx) else { return nil }
            var out = [SIMD4<Float>](repeating: SIMD4<Float>(0, 0, 0, 0), count: a.count)
            let sz = componentSize(a.ct)
            for i in 0..<a.count {
                let off = a.byteOffset + i * a.stride
                var vals = [Float](repeating: 0, count: 4)
                for k in 0..<4 {
                    let o = off + k * sz
                    guard o + sz <= bin.count else { return nil }
                    switch a.ct {
                    case 5121: vals[k] = Float(readUInt8(o))
                    case 5123: vals[k] = Float(readUInt16(o))
                    default: vals[k] = f32(o)
                    }
                }
                out[i] = SIMD4<Float>(vals[0], vals[1], vals[2], vals[3])
            }
            return out
        }
        func readMat4(_ idx: Int) -> [simd_float4x4] {
            guard let a = accInfo(idx) else { return [] }
            var out: [simd_float4x4] = []
            out.reserveCapacity(a.count)
            for i in 0..<a.count {
                let row = a.byteOffset + i * a.stride
                var v = [Float](repeating: 0, count: 16)
                for k in 0..<16 {
                    guard row + k * 4 + 4 <= bin.count else { break }
                    v[k] = f32(row + k * 4)
                }
                // glTF matrices are column-major.
                out.append(simd_float4x4(columns: (
                    SIMD4<Float>(v[0], v[1], v[2], v[3]),
                    SIMD4<Float>(v[4], v[5], v[6], v[7]),
                    SIMD4<Float>(v[8], v[9], v[10], v[11]),
                    SIMD4<Float>(v[12], v[13], v[14], v[15])
                )))
            }
            return out
        }

        // Node hierarchy
        var nodes: [CharacterNodeInfo] = []
        nodes.reserveCapacity(nodesJSON.count)
        for (i, nj) in nodesJSON.enumerated() {
            let tArr = nj["translation"] as? [NSNumber] ?? []
            let rArr = nj["rotation"] as? [NSNumber] ?? []
            let sArr = nj["scale"] as? [NSNumber] ?? []
            let t = tArr.count >= 3 ? SIMD3<Float>(tArr[0].floatValue, tArr[1].floatValue, tArr[2].floatValue) : SIMD3<Float>(0, 0, 0)
            let r = rArr.count >= 4 ? SIMD4<Float>(rArr[0].floatValue, rArr[1].floatValue, rArr[2].floatValue, rArr[3].floatValue) : SIMD4<Float>(0, 0, 0, 1)
            let s = sArr.count >= 3 ? SIMD3<Float>(sArr[0].floatValue, sArr[1].floatValue, sArr[2].floatValue) : SIMD3<Float>(1, 1, 1)
            let ch = (nj["children"] as? [NSNumber])?.map { $0.intValue } ?? []
            nodes.append(CharacterNodeInfo(name: nj["name"] as? String ?? "node\(i)", parent: nil, translation: t, rotation: r, scale: s, children: ch))
        }
        for (i, n) in nodes.enumerated() {
            for c in n.children where c >= 0 && c < nodes.count { nodes[c].parent = i }
        }
        let sceneRoots = ((root["scenes"] as? [[String: Any]])?.first?["nodes"] as? [NSNumber])?.map { $0.intValue }
            ?? nodes.indices.filter { nodes[$0].parent == nil }
        var order: [Int] = []
        var seen = Set<Int>()
        var queue: [Int] = sceneRoots.filter { $0 >= 0 && $0 < nodes.count }
        var qi = 0
        while qi < queue.count {
            let n = queue[qi]; qi += 1
            if !seen.insert(n).inserted { continue }
            order.append(n)
            for c in nodes[n].children where c >= 0 && c < nodes.count && !seen.contains(c) { queue.append(c) }
        }
        for i in nodes.indices where !seen.contains(i) { order.append(i) }
        // Mesh node & skin
        let meshNode = nodesJSON.firstIndex(where: { $0["mesh"] != nil }) ?? 0
        let skins = root["skins"] as? [[String: Any]] ?? []
        let skin = skins.first ?? [:]
        let jointNodes = (skin["joints"] as? [NSNumber])?.map { $0.intValue } ?? []
        let ibmIdx = (skin["inverseBindMatrices"] as? NSNumber)?.intValue ?? -1
        var inverseBind = ibmIdx >= 0 ? readMat4(ibmIdx) : []
        if inverseBind.count < jointNodes.count {
            inverseBind.append(contentsOf: [simd_float4x4](repeating: matrix_identity_float4x4, count: jointNodes.count - inverseBind.count))
        }
        // Materials
        let materialsJSON = root["materials"] as? [[String: Any]] ?? []
        let texturesJSON = root["textures"] as? [[String: Any]] ?? []
        let imagesJSON = root["images"] as? [[String: Any]] ?? []
        var materials: [CharacterMaterialSource] = []
        for mj in materialsJSON {
            let pbr = mj["pbrMetallicRoughness"] as? [String: Any] ?? [:]
            let bcf = (pbr["baseColorFactor"] as? [NSNumber])?.map { $0.floatValue } ?? [1, 1, 1, 1]
            let color = SIMD4<Float>(bcf.count > 0 ? bcf[0] : 1, bcf.count > 1 ? bcf[1] : 1, bcf.count > 2 ? bcf[2] : 1, bcf.count > 3 ? bcf[3] : 1)
            let mname = (mj["name"] as? String ?? "")
            let kind: Float
            if mname.contains("CarGlass") || mname.contains("CarLight") || mname.contains("CarTire") || mname.contains("CarTrim") || mname.contains("CarChrome") || mname.contains("CarPlate") || mname.contains("CarTail") {
                kind = 3
            } else if mname.contains("Hair") {
                kind = 1
            } else if mname.contains("Skin") || mname.contains("Eye") || mname.contains("Iris") || mname.contains("Pupil") || mname.contains("Lips") {
                kind = 0
            } else {
                kind = 2
            }
            var imgData: Data?
            if let bct = pbr["baseColorTexture"] as? [String: Any], let texIdx = (bct["index"] as? NSNumber)?.intValue,
               texIdx >= 0, texIdx < texturesJSON.count,
               let srcIdx = (texturesJSON[texIdx]["source"] as? NSNumber)?.intValue,
               srcIdx >= 0, srcIdx < imagesJSON.count,
               let bvIdx = (imagesJSON[srcIdx]["bufferView"] as? NSNumber)?.intValue,
               bvIdx >= 0, bvIdx < bufferViews.count {
                let bv = bufferViews[bvIdx]
                let start = (bv["byteOffset"] as? NSNumber)?.intValue ?? 0
                let len = (bv["byteLength"] as? NSNumber)?.intValue ?? 0
                if start >= 0, len > 0, start + len <= bin.count {
                    imgData = bin.subdata(in: start..<(start + len))
                }
            }
            materials.append(CharacterMaterialSource(imageData: imgData, baseColor: color, kind: kind))
        }
        if materials.isEmpty { materials = [CharacterMaterialSource(imageData: nil, baseColor: SIMD4<Float>(0.7, 0.65, 0.6, 1), kind: 2)] }
        // Mesh primitives
        let meshesJSON = root["meshes"] as? [[String: Any]] ?? []
        guard let mesh = meshesJSON.first else { return nil }
        let primsJSON = mesh["primitives"] as? [[String: Any]] ?? []
        var primitives: [CharacterPrimitiveData] = []
        var minY: Float = .greatestFiniteMagnitude
        var maxY: Float = -.greatestFiniteMagnitude
        var minZ: Float = .greatestFiniteMagnitude
        var maxZ: Float = -.greatestFiniteMagnitude
        for pj in primsJSON {
            let attrs = pj["attributes"] as? [String: NSNumber] ?? [:]
            guard let posIdx = attrs["POSITION"]?.intValue, let pos = readFloats(posIdx, comps: 3) else { continue }
            let count = pos.count / 3
            let normalIdx = attrs["NORMAL"]?.intValue ?? -1
            let norm = (normalIdx >= 0 ? readFloats(normalIdx, comps: 3) : nil) ?? [Float](repeating: 0, count: count * 3)
            let uvIdx = attrs["TEXCOORD_0"]?.intValue ?? -1
            let uv = (uvIdx >= 0 ? readFloats(uvIdx, comps: 2) : nil) ?? [Float](repeating: 0, count: count * 2)
            let jointIdx = attrs["JOINTS_0"]?.intValue ?? -1
            let jnt = (jointIdx >= 0 ? readJointVec4(jointIdx) : nil) ?? [SIMD4<Float>](repeating: SIMD4<Float>(0, 0, 0, 0), count: count)
            let weightIdx = attrs["WEIGHTS_0"]?.intValue ?? -1
            let wgt = (weightIdx >= 0 ? readFloats(weightIdx, comps: 4) : nil) ?? [Float]()
            let hasW = !wgt.isEmpty
            let idxIdx = (pj["indices"] as? NSNumber)?.intValue ?? -1
            let idx = idxIdx >= 0 ? (readUInts(idxIdx) ?? []) : (0..<UInt32(count)).map { $0 }
            var verts = [CharacterVertex]()
            verts.reserveCapacity(count)
            for i in 0..<count {
                let px = pos[i * 3], py = pos[i * 3 + 1], pz = pos[i * 3 + 2]
                minY = min(minY, py); maxY = max(maxY, py)
                minZ = min(minZ, pz); maxZ = max(maxZ, pz)
                let nx = i * 3 + 2 < norm.count ? norm[i * 3] : 0
                let ny = i * 3 + 2 < norm.count ? norm[i * 3 + 1] : 1
                let nz = i * 3 + 2 < norm.count ? norm[i * 3 + 2] : 0
                let u = i * 2 + 1 < uv.count ? uv[i * 2] : 0
                let v = i * 2 + 1 < uv.count ? uv[i * 2 + 1] : 0
                let j = i < jnt.count ? jnt[i] : SIMD4<Float>(0, 0, 0, 0)
                let w0 = hasW ? wgt[i * 4] : 1
                let w1 = hasW ? wgt[i * 4 + 1] : 0
                let w2 = hasW ? wgt[i * 4 + 2] : 0
                let w3 = hasW ? wgt[i * 4 + 3] : 0
                let matIdx0 = (pj["material"] as? NSNumber)?.intValue ?? 0
                let kind: Float = matIdx0 >= 0 && matIdx0 < materials.count ? materials[matIdx0].kind : 2
                verts.append(CharacterVertex(pos: SIMD4<Float>(px, py, pz, 1),
                                             normal: SIMD4<Float>(nx, ny, nz, 0),
                                             uvMat: SIMD4<Float>(u, v, kind, 0),
                                             joints: j,
                                             weights: SIMD4<Float>(w0, w1, w2, w3)))
            }
            let mat = (pj["material"] as? NSNumber)?.intValue ?? 0
            primitives.append(CharacterPrimitiveData(vertices: verts, indices: idx, material: mat))
        }
        // Animations
        let animationsJSON = root["animations"] as? [[String: Any]] ?? []
        var animations: [String: CharacterAnimationData] = [:]
        for aj in animationsJSON {
            let aname = aj["name"] as? String ?? "Animation"
            let samplers = aj["samplers"] as? [[String: Any]] ?? []
            let channels = aj["channels"] as? [[String: Any]] ?? []
            var byNode: [Int: [CharacterChannelData]] = [:]
            var duration: Float = 0
            for cj in channels {
                guard let target = cj["target"] as? [String: Any],
                      let node = (target["node"] as? NSNumber)?.intValue,
                      let pathStr = target["path"] as? String,
                      let si = (cj["sampler"] as? NSNumber)?.intValue,
                      si >= 0, si < samplers.count else { continue }
                let path: Int
                switch pathStr { case "translation": path = 0; case "rotation": path = 1; case "scale": path = 2; default: continue }
                let s = samplers[si]
                guard let inp = (s["input"] as? NSNumber)?.intValue, let outp = (s["output"] as? NSNumber)?.intValue else { continue }
                guard let times = readScalarFloats(inp) else { continue }
                let comps = path == 1 ? 4 : 3
                guard let flat = readFloats(outp, comps: comps) else { continue }
                var vals: [SIMD4<Float>] = []
                vals.reserveCapacity(times.count)
                for i in 0..<times.count {
                    let base = i * comps
                    if base + comps <= flat.count {
                        if comps == 4 {
                            vals.append(SIMD4<Float>(flat[base], flat[base + 1], flat[base + 2], flat[base + 3]))
                        } else {
                            vals.append(SIMD4<Float>(flat[base], flat[base + 1], flat[base + 2], path == 2 ? 1 : 0))
                        }
                    }
                }
                if let last = times.last { duration = max(duration, last) }
                if !times.isEmpty && vals.count >= times.count {
                    byNode[node, default: []].append(CharacterChannelData(path: path, times: times, values: vals))
                }
            }
            animations[aname] = CharacterAnimationData(name: aname, duration: duration, channelsByNode: byNode)
        }
        let height = max(0.1, (maxY > minY ? maxY - minY : 1.8))
        let length = max(0.2, (maxZ > minZ ? maxZ - minZ : height))
        var jointsFinal = jointNodes
        var invFinal = inverseBind
        if jointsFinal.isEmpty {
            jointsFinal = [meshNode]
            invFinal = [matrix_identity_float4x4]
        }
        return CharacterAsset(name: name, height: height, length: length, primitives: primitives, materials: materials,
                              nodes: nodes, nodeOrder: order, jointNodes: jointsFinal, inverseBind: invFinal,
                              meshNode: meshNode, animations: animations)
    }
}

// MARK: - GPU resources + real-time playback

final class CharacterPrimitiveGPU {
    let vertexBuffer: MTLBuffer
    let indexBuffer: MTLBuffer
    let indexCount: Int
    let texture: MTLTexture?
    init(vertexBuffer: MTLBuffer, indexBuffer: MTLBuffer, indexCount: Int, texture: MTLTexture?) {
        self.vertexBuffer = vertexBuffer; self.indexBuffer = indexBuffer; self.indexCount = indexCount; self.texture = texture
    }
}

final class CharacterGPUAsset {
    let asset: CharacterAsset
    let primitives: [CharacterPrimitiveGPU]
    var instanceRing = CharacterBufferRing()
    var jointRing = CharacterBufferRing()
    init(asset: CharacterAsset, primitives: [CharacterPrimitiveGPU]) {
        self.asset = asset; self.primitives = primitives
    }
}

struct CharacterBufferRing {
    private var buffers: [MTLBuffer?] = [nil, nil, nil]
    private var capacities: [Int] = [0, 0, 0]
    private var slot = 0
    mutating func upload<T>(_ array: [T], device: MTLDevice) -> MTLBuffer? {
        guard !array.isEmpty else { return nil }
        slot = (slot + 1) % buffers.count
        let stride = MemoryLayout<T>.stride
        let bytes = array.count * stride
        if buffers[slot] == nil || capacities[slot] < bytes {
            let cap = max(1024, max(bytes, capacities[slot] * 2))
            guard let fresh = device.makeBuffer(length: cap, options: .storageModeShared) else { return nil }
            buffers[slot] = fresh
            capacities[slot] = cap
        }
        guard let buf = buffers[slot] else { return nil }
        array.withUnsafeBytes { raw in
            if let base = raw.baseAddress { memcpy(buf.contents(), base, bytes) }
        }
        return buf
    }
}

/// One frame's prepared GPU batches for all residents of the city.
struct CharacterFrame {
    struct Batch {
        let gpu: CharacterGPUAsset
        let instances: MTLBuffer
        let joints: MTLBuffer
        let count: Int
    }
    var batches: [Batch] = []
}

// MARK: - Per-person / per-car data stored on disk (loaded on demand)

struct CharacterRecord: Codable {
    var index: Int
    var tone: Float
    var variant: Float
    var phase: Float
    var speed: Float
    var sway: Float
    var heightScale: Float
    var buildScale: Float
    var female: Int
    var skinTint: [Float]
    var hairTint: [Float]
    var clothesTint: [Float]
    var clothingPreference: String?
    var purpose: String

    static func make(index: Int, resident r: CityResident) -> CharacterRecord {
        let sh = 0.78 + 0.28 * cityHash(r.tone * 3.1 + 0.7, r.variant * 5.7 + 2.2)
        let warm = (cityHash(r.tone * 7.7 + 0.1, 3.3) - 0.5) * 0.11
        let skin = [sh * (1.03 + warm), sh * (0.98 + warm * 0.35), sh * 0.93]
        let hh = 0.80 + 0.34 * cityHash(r.tone * 4.1 + 1.3, 2.1)
        let hair = [hh * (0.98 + 0.10 * (cityHash(r.tone, 6.1) - 0.5)), hh * 0.96, hh * 0.90]
        let ch = 0.86 + 0.22 * cityHash(r.tone * 6.3 + 2.4, r.variant * 3.7 + 0.8)
        let clothes = [ch * (0.96 + 0.10 * (cityHash(r.tone * 2.2, 8.4) - 0.5)),
                       ch * (0.97 + 0.08 * (cityHash(r.tone * 5.1, 4.9) - 0.5)),
                       ch * (0.95 + 0.10 * (cityHash(r.tone * 7.9, 1.2) - 0.5))]
        return CharacterRecord(index: index, tone: r.tone, variant: r.variant,
                               phase: r.phase, speed: r.speed, sway: r.sway,
                               heightScale: 0.93 + 0.15 * cityHash(r.tone * 8.1, r.variant * 2.3),
                               buildScale: 0.94 + 0.12 * cityHash(r.tone * 2.7, r.variant * 6.1),
                               female: r.variant < 0.5 ? 1 : 0,
                               skinTint: skin, hairTint: hair, clothesTint: clothes,
                               clothingPreference: nil,
                               purpose: "home \(r.homeBlock) -> \(r.destinationBlocks)")
    }
}

struct CarRecord: Codable {
    var index: Int
    var type: Int       // 0 sedan, 1 van, 2 bus
    var color: [Float]  // body paint RGB
    var scale: Float
    var speedMultiplier: Float

    static func make(index: Int, spec: CityAgentSpec) -> CarRecord {
        let h1 = cityHash(spec.tone * 11.3 + 0.4, Float(index) * 1.37 + 3.1)
        let h2 = cityHash(spec.phase * 17.1 + 2.7, Float(index) * 0.73 + 0.9)
        let type = h1 < 0.58 ? 0 : (h1 < 0.84 ? 1 : 2)
        let palette: [[Float]] = [
            [0.62, 0.20, 0.18], [0.22, 0.34, 0.52], [0.74, 0.75, 0.72], [0.18, 0.19, 0.21],
            [0.66, 0.54, 0.22], [0.24, 0.40, 0.34], [0.46, 0.47, 0.49], [0.38, 0.26, 0.20],
            [0.56, 0.58, 0.60], [0.30, 0.38, 0.46]
        ]
        let col = palette[Int(h2 * Float(palette.count)) % palette.count]
        return CarRecord(index: index, type: type, color: col,
                         scale: 0.94 + 0.12 * h1, speedMultiplier: 0.88 + 0.24 * h2)
    }
}

/// Compact append-only line store: an index of byte offsets is kept in memory,
/// while the records themselves stay on disk and are decoded only when needed
/// (with a small LRU cache). This keeps most per-person/per-car data off RAM.
final class LineRecordStore<T: Codable> {
    let url: URL
    private var offsets: [UInt64] = []
    private var cache: [Int: T] = [:]
    private var order: [Int] = []
    private let maxCache: Int
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL, maxCache: Int = 64) {
        self.url = url
        self.maxCache = max(8, maxCache)
        indexFile()
    }

    private func indexFile() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path, contents: nil)
            return
        }
        guard let data = try? Data(contentsOf: url) else { return }
        var lineStart = 0
        for (i, b) in data.enumerated() {
            if b == 10 { // '\n'
                if i > lineStart {
                    offsets.append(UInt64(lineStart))
                }
                lineStart = i + 1
            }
        }
        if data.count > lineStart {
            offsets.append(UInt64(lineStart))
        }
    }

    var count: Int { offsets.count }

    private func appendRecord(_ rec: T) {
        guard let data = try? encoder.encode(rec) else { return }
        var line = data
        line.append(10)
        let start = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.uint64Value ?? 0
        if let fh = try? FileHandle(forWritingTo: url) {
            fh.seekToEndOfFile()
            fh.write(line)
            try? fh.close()
        }
        offsets.append(start)
    }

    func ensure(count: Int, generator: (Int) -> T) {
        var i = offsets.count
        while i < count {
            appendRecord(generator(i))
            i += 1
        }
    }

    func record(_ index: Int) -> T? {
        guard index >= 0, index < offsets.count else { return nil }
        if let c = cache[index] {
            if let pos = order.firstIndex(of: index) {
                order.remove(at: pos); order.append(index)
            }
            return c
        }
        let start = offsets[index]
        let end: UInt64 = index + 1 < offsets.count ? offsets[index + 1] : {
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.uint64Value ?? start
            return max(start, size)
        }()
        let len = Int(max(0, end - start))
        guard len > 0, let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        try? fh.seek(toOffset: start)
        let data = (try? fh.read(upToCount: len)) ?? nil
        try? fh.close()
        guard let d = data, let rec = try? decoder.decode(T.self, from: d) else { return nil }
        cache[index] = rec
        order.append(index)
        if order.count > maxCache {
            let evict = order.removeFirst()
            cache.removeValue(forKey: evict)
        }
        return rec
    }

    /// Replaces a record on disk (for editing free parameters) and reindexes.
    func replace(_ index: Int, with rec: T) {
        guard index >= 0, index < offsets.count else { return }
        var lines: [Data] = []
        for i in 0..<offsets.count {
            let start = offsets[i]
            let end: UInt64 = i + 1 < offsets.count ? offsets[i + 1] : {
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.uint64Value ?? start
                return max(start, size)
            }()
            if let fh = try? FileHandle(forReadingFrom: url) {
                try? fh.seek(toOffset: start)
                let d = ((try? fh.read(upToCount: Int(max(0, end - start)))) ?? nil) ?? Data()
                try? fh.close()
                if i == index, let nd = try? encoder.encode(rec) { lines.append(nd) }
                else { lines.append(d) }
            }
        }
        var out = Data()
        for l in lines { out.append(l); if l.last != 10 { out.append(10) } }
        try? out.write(to: url)
        offsets.removeAll(); cache.removeAll(); order.removeAll()
        indexFile()
    }
}

final class CharacterStore {
    static let shared = CharacterStore()
    private var peopleStores: [UInt64: LineRecordStore<CharacterRecord>] = [:]
    private var carStores: [UInt64: LineRecordStore<CarRecord>] = [:]
    private let dir: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        dir = base.appendingPathComponent("WorldSim", isDirectory: true).appendingPathComponent("Characters", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func key(_ seed: UInt64) -> String { String(format: "%016llX", seed) }

    func peopleStore(seed: UInt64, residents: [CityResident]) -> LineRecordStore<CharacterRecord> {
        let store: LineRecordStore<CharacterRecord>
        if let existing = peopleStores[seed] {
            store = existing
        } else {
            let url = dir.appendingPathComponent("\(key(seed)).people.jsonl")
            store = LineRecordStore(url: url, maxCache: 64)
            peopleStores[seed] = store
        }
        store.ensure(count: residents.count) { i in
            let r = residents[min(i, residents.count - 1)]
            return CharacterRecord.make(index: i, resident: r)
        }
        return store
    }

    func carStore(seed: UInt64, specs: [CityAgentSpec]) -> LineRecordStore<CarRecord> {
        let store: LineRecordStore<CarRecord>
        if let existing = carStores[seed] {
            store = existing
        } else {
            let url = dir.appendingPathComponent("\(key(seed)).cars.jsonl")
            store = LineRecordStore(url: url, maxCache: 32)
            carStores[seed] = store
        }
        store.ensure(count: specs.count) { i in
            let s = specs[min(i, specs.count - 1)]
            return CarRecord.make(index: i, spec: s)
        }
        return store
    }
}

// MARK: - Real-time character + vehicle pass

final class CharacterPass {
    private let device: MTLDevice
    private var gpuAssets: [String: CharacterGPUAsset] = [:]
    private let pipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let textureSampler: MTLSamplerState
    private let characterNames = [
        "human_male_tunic", "human_female_dress", "human_male_coat",
        "human_female_dress_modern", "human_male_modern",
        "human_male_bare", "human_female_bare", "human_male_cloak", "human_female_cloak"
    ]
    private let vehicleNames = ["car_sedan", "car_van", "car_bus"]
    private static let strideCycleAsset: Float = 4.0 * 0.27

    init(device: MTLDevice, library: MTLLibrary, colorPixelFormat: MTLPixelFormat,
         depthPixelFormat: MTLPixelFormat, sampleCount: Int) {
        self.device = device
        let desc = MTLRenderPipelineDescriptor()
        desc.label = "CharacterSkinned"
        desc.vertexFunction = library.makeFunction(name: "characterVertex")
        desc.fragmentFunction = library.makeFunction(name: "characterFragment")
        desc.rasterSampleCount = sampleCount
        desc.colorAttachments[0].pixelFormat = colorPixelFormat
        desc.depthAttachmentPixelFormat = depthPixelFormat
        pipeline = try! device.makeRenderPipelineState(descriptor: desc)
        let sdesc = MTLRenderPipelineDescriptor()
        sdesc.label = "CharacterShadow"
        sdesc.vertexFunction = library.makeFunction(name: "characterShadowVertex")
        sdesc.rasterSampleCount = sampleCount
        sdesc.colorAttachments[0].pixelFormat = .invalid
        sdesc.depthAttachmentPixelFormat = depthPixelFormat
        shadowPipeline = try! device.makeRenderPipelineState(descriptor: sdesc)
        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear; sd.mipFilter = .linear
        sd.sAddressMode = .repeat; sd.tAddressMode = .repeat
        textureSampler = device.makeSamplerState(descriptor: sd)!
        loadAssets()
    }

    private func loadAssets() {
        for name in characterNames + vehicleNames {
            guard let asset = CharacterAsset.load(named: name) else {
                NSLog("WorldSim: 3D asset missing: \(name).glb")
                continue
            }
            var prims: [CharacterPrimitiveGPU] = []
            var texCache: [Int: MTLTexture] = [:]
            for p in asset.primitives {
                guard !p.vertices.isEmpty, !p.indices.isEmpty else { continue }
                let vLen = p.vertices.count * MemoryLayout<CharacterVertex>.stride
                let iLen = p.indices.count * MemoryLayout<UInt32>.stride
                guard let vb = device.makeBuffer(bytes: p.vertices, length: vLen, options: .storageModeShared),
                      let ib = device.makeBuffer(bytes: p.indices, length: iLen, options: .storageModeShared) else { continue }
                let matIdx = p.material
                let tex: MTLTexture?
                if let cached = texCache[matIdx] { tex = cached }
                else {
                    let src = matIdx >= 0 && matIdx < asset.materials.count ? asset.materials[matIdx] : CharacterMaterialSource(imageData: nil, baseColor: SIMD4<Float>(1, 1, 1, 1))
                    let created = CharacterPass.makeTexture(data: src.imageData, color: src.baseColor, device: device)
                    if let c = created { texCache[matIdx] = c }
                    tex = created
                }
                prims.append(CharacterPrimitiveGPU(vertexBuffer: vb, indexBuffer: ib, indexCount: p.indices.count, texture: tex))
            }
            gpuAssets[name] = CharacterGPUAsset(asset: asset, primitives: prims)
        }
    }

    private static func makeTexture(data: Data?, color: SIMD4<Float>, device: MTLDevice) -> MTLTexture? {
        if let d = data, let src = CGImageSourceCreateWithData(d as CFData, nil),
           let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            let loader = MTKTextureLoader(device: device)
            let opts: [MTKTextureLoader.Option: Any] = [.SRGB: false, .generateMipmaps: true, .origin: MTKTextureLoader.Origin.topLeft]
            if let t = try? loader.newTexture(cgImage: cg, options: opts) { return t }
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        let rr: Float = min(max(color.x, 0), 1) * 255
        let gg: Float = min(max(color.y, 0), 1) * 255
        let bb: Float = min(max(color.z, 0), 1) * 255
        var px: [UInt8] = [UInt8(rr), UInt8(gg), UInt8(bb), 255]
        tex.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &px, bytesPerRow: 4)
        return tex
    }

    // MARK: Route sampling and purposeful movement

    private struct DrawState {
        let assetName: String
        let model: simd_float4x4
        let skinTint: SIMD4<Float>
        let hairTint: SIMD4<Float>
        let clothTint: SIMD4<Float>
        let animation: String
        let animationTime: Float
    }

    private static func samplePath(_ r: CityResident, dist rawDist: Float) -> (pos: SIMD2<Float>, tan: SIMD2<Float>) {
        let n = r.path.count
        guard n >= 2, r.length > 0.0001 else { return (r.path.first ?? SIMD2<Float>(0, 0), SIMD2<Float>(0, 1)) }
        let d = min(max(rawDist, 0), r.length)
        var lo = 0, hi = r.cum.count - 1
        while lo + 1 < hi {
            let mid = (lo + hi) / 2
            if r.cum[mid] <= d { lo = mid } else { hi = mid }
        }
        let i0 = min(lo, n - 1), i1 = (i0 + 1) % n
        let a = r.path[i0], b = r.path[i1]
        let segLen = max(simd_distance(a, b), 0.0001)
        let c0 = r.cum[i0], c1 = r.cum[min(i1, r.cum.count - 1)]
        let f = min(max((d - c0) / max(c1 - c0, 0.00001), 0), 1)
        let p = a + (b - a) * f
        var t = (b - a) / segLen
        if simd_length(t) < 0.0001 { t = SIMD2<Float>(0, 1) }
        return (p, t)
    }

    private struct RouteSample {
        var pos: SIMD2<Float>
        var yaw: Float
        var dwelling: Bool
        var activity: Int
        var dwellElapsed: Float
        var walkDist: Float
    }

    private static func routeState(_ r: CityResident, speed rawSpeed: Float, phase: Float, time: Float) -> RouteSample {
        let speed = max(rawSpeed, 0.004)
        let walkTime = r.length / speed
        let cycle = max(walkTime + r.dwellTotal, 0.1)
        var t = (time + phase * cycle).truncatingRemainder(dividingBy: cycle)
        if t < 0 { t += cycle }
        let stops = r.stops.sorted { $0.distance < $1.distance }
        var dwelling = false
        var dwellDist: Float = 0
        var dwellAnim = 0
        var dwellElapsed: Float = 0
        var elapsedDwellBefore: Float = 0
        for st in stops {
            let arrive = st.distance / speed + elapsedDwellBefore
            if t >= arrive && t < arrive + st.dwell {
                dwelling = true; dwellDist = st.distance; dwellAnim = st.activity; dwellElapsed = t - arrive
                break
            }
            if t >= arrive + st.dwell { elapsedDwellBefore += st.dwell }
        }
        let walkDist = dwelling ? 0 : min(r.length, max(0, (t - elapsedDwellBefore) * speed))
        let dist = dwelling ? dwellDist : walkDist
        let samp = CharacterPass.samplePath(r, dist: dist)
        var yaw = atan2f(samp.tan.x, samp.tan.y)
        if dwelling { yaw += 0.12 * sinf(time * 0.05 + phase * 17.0) }
        return RouteSample(pos: samp.pos, yaw: yaw, dwelling: dwelling, activity: dwelling ? dwellAnim : -1,
                           dwellElapsed: dwellElapsed, walkDist: walkDist)
    }

    private static func isVisible(_ pos: SIMD3<Float>, viewProj: simd_float4x4) -> Bool {
        let clip = viewProj * SIMD4<Float>(pos.x, pos.y + 0.04, pos.z, 1)
        if clip.w <= 0.001 { return false }
        let x = clip.x / clip.w, y = clip.y / clip.w, z = clip.z / clip.w
        return x > -1.15 && x < 1.15 && y > -1.15 && y < 1.15 && z > -0.05 && z < 1.05
    }

    /// Era, local temperature/season and the rise of the garment industry
    /// decide how covered a person is. In ancient warm summers people wear
    /// minimal wraps (men and women topless); cool areas get cloaks/tunics;
    /// as the garment industry matures (Industrial Age onward) everyone is
    /// fully clothed regardless of climate.
    private static func chooseAssetName(record: CharacterRecord, resident r: CityResident, index: Int,
                                        development: Double, temperatureC: Float, season: CitySeason,
                                        biome: Biome) -> String {
        let female = (record.female == 1)
        let era = min(13, max(0, Int(floor(development))))
        let industry = smoothstepf(2.5, 8.5, Float(development))
        let tempAdj = temperatureC + (season == .summer ? 2.0 : (season == .winter ? -2.0 : 0.0))
        let warm = smoothstepf(11.0, 23.0, tempAdj)
        let cold = smoothstepf(13.0, 2.0, tempAdj)
        // Stone Age in warm lands: everyone, men and women, goes topless in a
        // simple lower wrap. The bare asset already carries that wrap.
        let stoneAge = development < 1.0 && (era == 0)
        let warmLand = biome == .rainforest || biome == .savanna || biome == .desert
        if stoneAge && (warmLand || tempAdj >= 20.0) {
            return female ? "human_female_bare" : "human_male_bare"
        }
        let bareChance = (1.0 - industry) * warm
        let cloakChance = (1.0 - industry) * (0.18 + 0.82 * cold)
        let h1 = cityHash(record.tone * 19.7 + 0.3, Float(index) * 1.731 + 4.1)
        let h2 = cityHash(record.tone * 7.3 + 2.1, Float(index) * 0.913 + 1.7)
        var choice = "full"
        if let pref = record.clothingPreference?.lowercased() {
            switch pref {
            case "bare", "minimal": choice = "bare"
            case "cloak", "cold": choice = "cloak"
            case "light", "tunic": choice = "full"
            case "full", "modern": choice = "full"
            default: break
            }
            if choice == "full" && pref != "light" && pref != "tunic" && pref != "full" && pref != "modern" {
                choice = h1 < bareChance ? "bare" : (h2 < cloakChance ? "cloak" : "full")
            }
        } else {
            if h1 < bareChance { choice = "bare" }
            else if h2 < cloakChance { choice = "cloak" }
        }
        // Fully clothed from the Industrial Age / mature garment industry onward.
        if development >= 8.5 { choice = "full" }
        if choice == "bare" {
            return female ? "human_female_bare" : "human_male_bare"
        }
        if choice == "cloak" {
            return female ? "human_female_cloak" : "human_male_cloak"
        }
        if era >= 12 {
            return female ? "human_female_dress_modern" : "human_male_modern"
        } else if era >= 6 {
            return female ? "human_female_dress" : "human_male_coat"
        } else {
            return female ? "human_female_dress" : "human_male_tunic"
        }
    }

    private func buildCharacterStates(layout: CityMapLayout, peopleStore: LineRecordStore<CharacterRecord>,
                                      development: Double, temperatureC: Float, season: CitySeason,
                                      viewProj: simd_float4x4, time: Float) -> [DrawState] {
        var out: [DrawState] = []
        out.reserveCapacity(layout.residents.count)
        for (ri, r) in layout.residents.enumerated() {
            // Lightweight position test first; only visible people are loaded from disk.
            let probe = CharacterPass.routeState(r, speed: r.speed, phase: r.phase, time: time)
            let probeY = CitySceneBuilder.terrainHeight(x: probe.pos.x, z: probe.pos.y, layout: layout) + 0.035
            if !CharacterPass.isVisible(SIMD3<Float>(probe.pos.x, probeY, probe.pos.y), viewProj: viewProj) { continue }
            guard let rec = peopleStore.record(ri) else { continue }
            let state = CharacterPass.routeState(r, speed: rec.speed, phase: rec.phase, time: time)
            let gx = state.pos.x, gz = state.pos.y
            let gy = CitySceneBuilder.terrainHeight(x: gx, z: gz, layout: layout) + 0.0025
            if !CharacterPass.isVisible(SIMD3<Float>(gx, gy + 0.03, gz), viewProj: viewProj) { continue }
            let assetName = CharacterPass.chooseAssetName(record: rec, resident: r, index: ri,
                                                           development: development, temperatureC: temperatureC,
                                                           season: season, biome: layout.biome)
            guard let gpu = gpuAssets[assetName] else { continue }
            let female = rec.female == 1
            let baseHeight: Float = 0.086 * (0.94 + 0.11 * cityHash(rec.tone, 3.1)) * (female ? 0.98 : 1.0)
            let scaleY = baseHeight * rec.heightScale / gpu.asset.height
            let scaleH = scaleY * rec.buildScale
            let cs = cosf(state.yaw), sn = sinf(state.yaw)
            let model = simd_float4x4(columns: (
                SIMD4<Float>(cs * scaleH, 0, -sn * scaleH, 0),
                SIMD4<Float>(0, scaleY, 0, 0),
                SIMD4<Float>(sn * scaleH, 0, cs * scaleH, 0),
                SIMD4<Float>(gx, gy, gz, 1)
            ))
            let anim: String
            var animTime: Float
            if state.dwelling {
                switch state.activity {
                case 1: anim = "Talk"; animTime = state.dwellElapsed
                case 2: anim = "Sit"; animTime = state.dwellElapsed
                case 3:
                    let pickDur = gpu.asset.animations["PickUp"]?.duration ?? 2.5
                    if state.dwellElapsed < pickDur { anim = "PickUp"; animTime = state.dwellElapsed }
                    else { anim = "Idle"; animTime = state.dwellElapsed - pickDur }
                default: anim = "Idle"; animTime = state.dwellElapsed
                }
            } else {
                anim = "Walk"
                let walkDur = gpu.asset.animations["Walk"]?.duration ?? 1.3333
                let strideWorld = CharacterPass.strideCycleAsset * scaleY
                animTime = state.walkDist / max(strideWorld, 0.0001) * walkDur
            }
            let st = rec.skinTint.count >= 3 ? rec.skinTint : [1, 1, 1]
            let ht = rec.hairTint.count >= 3 ? rec.hairTint : [1, 1, 1]
            let ct = rec.clothesTint.count >= 3 ? rec.clothesTint : [1, 1, 1]
            out.append(DrawState(assetName: assetName, model: model,
                                 skinTint: SIMD4<Float>(st[0], st[1], st[2], 1),
                                 hairTint: SIMD4<Float>(ht[0], ht[1], ht[2], 1),
                                 clothTint: SIMD4<Float>(ct[0], ct[1], ct[2], 1),
                                 animation: anim, animationTime: animTime))
        }
        return out
    }

    private func buildVehicleStates(layout: CityMapLayout, carStore: LineRecordStore<CarRecord>,
                                    development: Double, population: Double,
                                    viewProj: simd_float4x4, time: Float) -> [DrawState] {
        guard development >= 9.45, !layout.cars.isEmpty else { return [] }
        let streets = layout.streets
        guard !streets.isEmpty else { return [] }
        let carCount = min(layout.cars.count, max(4, Int(population / 330.0) + 3), 26)
        let chaos: Float = 0.25
        var out: [DrawState] = []
        for i in 0..<carCount {
            let sp = layout.cars[i]
            guard sp.streetIndex >= 0, sp.streetIndex < streets.count else { continue }
            let st = streets[sp.streetIndex]
            if st.surfaceLevel(development: development) < 2 { continue }
            let rec0 = carStore.record(i)
            let speedMul: Float = rec0?.speedMultiplier ?? 1.0
            let dir: Float = sp.dir >= 0 ? 1 : -1
            let swayTerm: Float = 1.0 + chaos * (sp.sway - 0.5) * 0.5
            let travelSpeed: Float = sp.speed * speedMul * swayTerm
            let frac: Float = sp.phase + dir * (time * travelSpeed / max(st.length, 0.01))
            let samp = st.sample(frac)
            let visualScale = CitySceneBuilder.streetVisualWidthScale(st, development: development,
                                                                      settlement: layout.settlementClass, population: population)
            let halfW = st.width * visualScale * 0.5
            let laneCenter: Float = -dir * halfW * 0.48
            let laneJitter: Float = (sp.lane - 0.5) * halfW * 0.10
            let laneWander: Float = chaos * halfW * 0.18 * sinf(time * 1.6 + sp.phase * 30)
            let lane: Float = laneCenter + laneJitter + laneWander
            let nx = -samp.tangent.y
            let nz = samp.tangent.x
            let x = samp.pos.x + nx * lane
            let z = samp.pos.y + nz * lane
            let yaw = atan2f(samp.tangent.x * dir, samp.tangent.y * dir)
            let y = CitySceneBuilder.terrainHeight(x: x, z: z, layout: layout) + 0.004
            if !CharacterPass.isVisible(SIMD3<Float>(x, y + 0.03, z), viewProj: viewProj) { continue }
            guard let rec = carStore.record(i) else { continue }
            let assetName: String
            switch rec.type {
            case 1: assetName = "car_van"
            case 2: assetName = "car_bus"
            default: assetName = "car_sedan"
            }
            guard let gpu = gpuAssets[assetName] else { continue }
            let baseTargetHeight: Float = rec.type == 2 ? 0.105 : (rec.type == 1 ? 0.076 : 0.064)
            let scale = baseTargetHeight * rec.scale / gpu.asset.height
            let cs = cosf(yaw), sn = sinf(yaw)
            let model = simd_float4x4(columns: (
                SIMD4<Float>(cs * scale, 0, -sn * scale, 0),
                SIMD4<Float>(0, scale, 0, 0),
                SIMD4<Float>(sn * scale, 0, cs * scale, 0),
                SIMD4<Float>(x, y, z, 1)
            ))
            let col = rec.color.count >= 3 ? rec.color : [0.6, 0.2, 0.18]
            out.append(DrawState(assetName: assetName, model: model,
                                 skinTint: SIMD4<Float>(1, 1, 1, 1),
                                 hairTint: SIMD4<Float>(1, 1, 1, 1),
                                 clothTint: SIMD4<Float>(col[0], col[1], col[2], 1),
                                 animation: "", animationTime: 0))
        }
        return out
    }

    func prepare(layout: CityMapLayout, development: Double, population: Double,
                 temperatureC: Float = 18, season: CitySeason = .summer,
                 viewProj: simd_float4x4 = matrix_identity_float4x4, time: Float) -> CharacterFrame {
        var frame = CharacterFrame()
        let peopleStore = CharacterStore.shared.peopleStore(seed: layout.seed, residents: layout.residents)
        let carStore = CharacterStore.shared.carStore(seed: layout.seed, specs: layout.cars)
        var states = buildCharacterStates(layout: layout, peopleStore: peopleStore, development: development,
                                          temperatureC: temperatureC, season: season, viewProj: viewProj, time: time)
        states.append(contentsOf: buildVehicleStates(layout: layout, carStore: carStore, development: development,
                                                      population: population, viewProj: viewProj, time: time))
        var grouped: [String: [DrawState]] = [:]
        for s in states { grouped[s.assetName, default: []].append(s) }
        for name in characterNames + vehicleNames {
            guard let list = grouped[name], !list.isEmpty, let gpu = gpuAssets[name] else { continue }
            let jointCount = max(1, gpu.asset.jointNodes.count)
            var instances: [CharacterInstanceGPU] = []
            instances.reserveCapacity(list.count)
            var joints: [simd_float4x4] = []
            joints.reserveCapacity(list.count * jointCount)
            for (i, s) in list.enumerated() {
                let jm = gpu.asset.jointMatrices(animationName: s.animation, time: s.animationTime)
                if jm.count == jointCount {
                    joints.append(contentsOf: jm)
                } else {
                    for k in 0..<jointCount { joints.append(k < jm.count ? jm[k] : matrix_identity_float4x4) }
                }
                instances.append(CharacterInstanceGPU(model: s.model, skinTint: s.skinTint, hairTint: s.hairTint,
                                                      clothTint: s.clothTint,
                                                      jointInfo: SIMD4<Float>(Float(i), 0, 0, 0)))
            }
            guard let ib = gpu.instanceRing.upload(instances, device: device),
                  let jb = gpu.jointRing.upload(joints, device: device) else { continue }
            frame.batches.append(CharacterFrame.Batch(gpu: gpu, instances: ib, joints: jb, count: list.count))
        }
        return frame
    }

    func encodeShadow(enc: MTLRenderCommandEncoder, uniforms: inout CitySceneUniforms, frame: CharacterFrame) {
        guard !frame.batches.isEmpty else { return }
        let uLen = MemoryLayout<CitySceneUniforms>.stride
        enc.setRenderPipelineState(shadowPipeline)
        enc.setCullMode(.none)
        enc.setVertexBytes(&uniforms, length: uLen, index: 1)
        for b in frame.batches {
            enc.setVertexBuffer(b.joints, offset: 0, index: 2)
            enc.setVertexBuffer(b.instances, offset: 0, index: 3)
            for p in b.gpu.primitives {
                enc.setVertexBuffer(p.vertexBuffer, offset: 0, index: 0)
                enc.drawIndexedPrimitives(type: .triangle, indexCount: p.indexCount, indexType: .uint32,
                                          indexBuffer: p.indexBuffer, indexBufferOffset: 0,
                                          instanceCount: b.count, baseVertex: 0, baseInstance: 0)
            }
        }
    }

    func encode(enc: MTLRenderCommandEncoder, uniforms: inout CitySceneUniforms, frame: CharacterFrame,
                shadowTexture: MTLTexture?, shadowSampler: MTLSamplerState?) {
        guard !frame.batches.isEmpty else { return }
        let uLen = MemoryLayout<CitySceneUniforms>.stride
        enc.setRenderPipelineState(pipeline)
        enc.setCullMode(.none)
        enc.setVertexBytes(&uniforms, length: uLen, index: 1)
        enc.setFragmentBytes(&uniforms, length: uLen, index: 0)
        if let st = shadowTexture, let ss = shadowSampler {
            enc.setFragmentTexture(st, index: 0)
            enc.setFragmentSamplerState(ss, index: 0)
        }
        enc.setFragmentSamplerState(textureSampler, index: 1)
        for b in frame.batches {
            enc.setVertexBuffer(b.joints, offset: 0, index: 2)
            enc.setVertexBuffer(b.instances, offset: 0, index: 3)
            for p in b.gpu.primitives {
                enc.setVertexBuffer(p.vertexBuffer, offset: 0, index: 0)
                if let tex = p.texture { enc.setFragmentTexture(tex, index: 1) }
                enc.drawIndexedPrimitives(type: .triangle, indexCount: p.indexCount, indexType: .uint32,
                                          indexBuffer: p.indexBuffer, indexBufferOffset: 0,
                                          instanceCount: b.count, baseVertex: 0, baseInstance: 0)
            }
        }
    }
}
