import Foundation

struct Workshop {
    private let data: Data
    private var cursor = 0
    private let invalid = RenderError.unavailable("The bundled Blender mesh archive is corrupt. Rebuild ENCORE.")

    init(_ url: URL) throws { data = try Data(contentsOf: url,options: .mappedIfSafe) }

    private mutating func count(_ upper: Int) throws -> Int {
        guard data.count - cursor >= 4 else { throw invalid }
        defer { cursor += 4 }
        let value = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: cursor,as: UInt32.self) })
        guard value > 0, value <= upper else { throw invalid }
        return value
    }

    private mutating func bytes(_ length: Int) throws -> Data.SubSequence {
        guard data.count - cursor >= length else { throw invalid }
        defer { cursor += length }
        return data[cursor..<(cursor+length)]
    }

    mutating func read() throws -> [String:Geometry] {
        guard try bytes(8) == Data("ENCORE01".utf8) else { throw invalid }
        var library: [String:Geometry] = [:]
        for _ in 0..<(try count(256)) {
            let size = try count(64)
            let name = String(decoding: try bytes(size),as: UTF8.self)
            let vertices = try count(65535)
            let indices = try count(65535 * 12)
            guard indices % 3 == 0, library[name] == nil else { throw invalid }
            let packed = try bytes(vertices * MemoryLayout<Vertex>.stride)
            let mesh = packed.withUnsafeBytes { raw in
                (0..<vertices).map { raw.loadUnaligned(fromByteOffset: $0 * MemoryLayout<Vertex>.stride,as: Vertex.self) }
            }
            let triangles = try bytes(indices * 2).withUnsafeBytes { raw in
                (0..<indices).map { raw.loadUnaligned(fromByteOffset: $0 * 2,as: UInt16.self) }
            }
            guard triangles.allSatisfy({ Int($0) < vertices }) else { throw invalid }
            library[name] = Geometry(vertices: mesh,indices: triangles)
        }
        guard cursor == data.count else { throw invalid }
        return library
    }
}
