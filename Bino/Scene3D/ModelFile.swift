import Foundation
import simd

// Meshes made by Tools/make_models.py: a list of named parts with plain vertex buffers.
enum ModelFile {
    static func parts(_ name: String) -> [String: MeshWriter] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mesh"), let data = try? Data(contentsOf: url) else { return [:] }
        return data.withUnsafeBytes { bytes in
            var place = 0, result: [String: MeshWriter] = [:]
            func number() -> Int? {
                guard place + 4 <= bytes.count else { return nil }
                defer { place += 4 }
                return Int(bytes.loadUnaligned(fromByteOffset: place, as: UInt32.self))
            }
            for _ in 0..<(number() ?? 0) {
                guard place + 8 <= bytes.count else { return [:] }
                let title = String(decoding: bytes[place..<place + 8].prefix { $0 != 0 }, as: UTF8.self)
                place += 8
                guard let vertices = number(), let count = number(), place + vertices * 32 + count * 4 <= bytes.count else { return [:] }
                func float(_ vertex: Int, _ index: Int) -> Float { bytes.loadUnaligned(fromByteOffset: place + vertex * 32 + index * 4, as: Float.self) }
                let positions = (0..<vertices).map { Vector(float($0, 0), float($0, 1), float($0, 2)) }
                let normals = (0..<vertices).map { Vector(float($0, 3), float($0, 4), float($0, 5)) }
                let uvs = (0..<vertices).map { SIMD2(float($0, 6), float($0, 7)) }
                place += vertices * 32
                let indices = (0..<count).map { bytes.loadUnaligned(fromByteOffset: place + $0 * 4, as: UInt32.self) }
                place += count * 4
                result[title] = MeshWriter(positions: positions, normals: normals, uvs: uvs, indices: indices)
            }
            return result
        }
    }
}
