import Foundation

/// 一个 MP4 atom：size(4) + type(4)（size==1 时再 8 字节 largesize）。
struct MP4Atom: Equatable, Sendable {
    var typeBytes: [UInt8]
    var headerLength: Int
    var start: Int
    var payloadStart: Int
    var end: Int

    func isType(_ ascii: String) -> Bool {
        typeBytes == Array(ascii.utf8)
    }

    func isType(_ bytes: [UInt8]) -> Bool {
        typeBytes == bytes
    }
}

enum MP4Atoms {
    static func parse(_ data: Data, from start: Int, to end: Int) -> [MP4Atom]? {
        guard start >= 0, end <= data.count, start <= end else { return nil }
        var atoms: [MP4Atom] = []
        var offset = start
        while offset < end {
            guard offset + 8 <= end else { return nil }
            guard let size32 = TagBytes.u32BE(data, at: offset) else { return nil }
            var size = size32
            var header = 8
            if size32 == 1 {
                guard offset + 16 <= end,
                      let large = TagBytes.u64BE(data, at: offset + 8),
                      large <= UInt64(Int.max) else { return nil }
                size = Int(large)
                header = 16
            } else if size32 == 0 {
                size = end - offset
            }
            guard size >= header, offset + size <= end else { return nil }
            guard let typeBytes = TagBytes.bytes(data, at: offset + 4, count: 4) else {
                return nil
            }
            atoms.append(MP4Atom(typeBytes: typeBytes, headerLength: header, start: offset,
                                 payloadStart: offset + header, end: offset + size))
            offset += size
        }
        return atoms
    }

    static func find(_ atoms: [MP4Atom], _ ascii: String) -> MP4Atom? {
        atoms.first { $0.isType(ascii) }
    }

    static func raw(_ data: Data, _ atom: MP4Atom) -> Data? {
        TagBytes.slice(data, atom.start..<atom.end)
    }

    static func atom(typeBytes: [UInt8], payload: Data) -> Data? {
        guard typeBytes.count == 4, payload.count <= 0xFFFF_FFFF - 8 else { return nil }
        var out = Data()
        TagBytes.appendBE32(payload.count + 8, to: &out)
        out.append(contentsOf: typeBytes)
        out.append(payload)
        return out
    }

    static func atom(type ascii: String, payload: Data) -> Data? {
        atom(typeBytes: Array(ascii.utf8), payload: payload)
    }

    static func container(typeBytes: [UInt8], children: [Data]) -> Data? {
        var payload = Data()
        for child in children { payload.append(child) }
        return atom(typeBytes: typeBytes, payload: payload)
    }

    static func container(type ascii: String, children: [Data]) -> Data? {
        container(typeBytes: Array(ascii.utf8), children: children)
    }
}
