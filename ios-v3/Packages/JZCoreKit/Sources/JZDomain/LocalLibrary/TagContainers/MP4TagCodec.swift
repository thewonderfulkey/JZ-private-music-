import Foundation

/// M4A：ilst 文本/封面 item 的读写、meta 的 hdlr、mvhd 时长、stco/co64 整体移位。
enum MP4TagCodec {
    static let titleKey: [UInt8] = [0xA9] + Array("nam".utf8)
    static let artistKey: [UInt8] = [0xA9] + Array("ART".utf8)
    static let albumKey: [UInt8] = [0xA9] + Array("alb".utf8)
    static let lyricsKey: [UInt8] = [0xA9] + Array("lyr".utf8)
    static let genreKey: [UInt8] = [0xA9] + Array("gen".utf8)
    static let yearKey: [UInt8] = [0xA9] + Array("day".utf8)
    static let coverKey: [UInt8] = Array("covr".utf8)

    // MARK: - 读

    static func itemText(_ data: Data, item: MP4Atom) -> String? {
        guard let values = MP4Atoms.parse(data, from: item.payloadStart, to: item.end),
              let valueAtom = values.first(where: { $0.isType("data") }) else {
            return nil
        }
        let start = valueAtom.payloadStart
        guard valueAtom.end - start >= 8,
              let kind = TagBytes.u32BE(data, at: start),
              let valueData = TagBytes.slice(data, (start + 8)..<valueAtom.end) else {
            return nil
        }
        switch kind & 0x00FF_FFFF {
        case 2:
            return TagBytes.cleanTextField(decodeUTF16(valueData))
        default:
            return TagBytes.cleanTextField(String(decoding: valueData, as: UTF8.self))
        }
    }

    /// `gnre` 数字流派（值 = ID3v1 流派码 + 1）；返回 ID3 流派码文本供 GenreVocabulary 映射。
    static func itemGenreCode(_ data: Data, item: MP4Atom) -> String? {
        guard let values = MP4Atoms.parse(data, from: item.payloadStart, to: item.end),
              let valueAtom = values.first(where: { $0.isType("data") }) else { return nil }
        let start = valueAtom.payloadStart
        guard valueAtom.end - start >= 10,
              let stored = TagBytes.u16BE(data, at: start + 8), stored > 0 else { return nil }
        return String(stored - 1)
    }

    static func itemCover(_ data: Data, item: MP4Atom) -> Data? {
        guard let values = MP4Atoms.parse(data, from: item.payloadStart, to: item.end),
              let valueAtom = values.first(where: { $0.isType("data") }) else {
            return nil
        }
        let start = valueAtom.payloadStart
        guard valueAtom.end - start > 8,
              let cover = TagBytes.slice(data, (start + 8)..<valueAtom.end),
              !cover.isEmpty else { return nil }
        return cover
    }

    private static func decodeUTF16(_ data: Data) -> String? {
        var bytes = Array(data)
        while let last = bytes.last, last == 0 { bytes.removeLast() }
        if bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xFE {
            return String(bytes: bytes.dropFirst(2), encoding: .utf16LittleEndian)
        }
        if bytes.count >= 2, bytes[0] == 0xFE, bytes[1] == 0xFF {
            return String(bytes: bytes.dropFirst(2), encoding: .utf16BigEndian)
        }
        return String(bytes: bytes, encoding: .utf16BigEndian)
    }

    // MARK: - 写

    static func replaces(_ item: MP4Atom, fields: TagFieldSet) -> Bool {
        if item.isType(titleKey) { return TagBytes.nullFree(fields.title) != nil }
        if item.isType(artistKey) { return TagBytes.nullFree(fields.artist) != nil }
        if item.isType(albumKey) { return TagBytes.nullFree(fields.album) != nil }
        if item.isType(lyricsKey) { return TagBytes.nullFree(fields.lyrics) != nil }
        if item.isType(coverKey) { return !(fields.coverData?.isEmpty ?? true) }
        return false
    }

    static func textItem(key: [UInt8], text: String) -> Data? {
        let textBytes = Array(text.utf8)
        guard textBytes.count <= 0x7FFF_FFFF else { return nil }
        var payload = Data([0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00])
        payload.append(contentsOf: textBytes)
        guard let valueAtom = MP4Atoms.atom(type: "data", payload: payload) else { return nil }
        return MP4Atoms.atom(typeBytes: key, payload: valueAtom)
    }

    static func coverItem(_ cover: Data) -> Data? {
        var payload = Data()
        TagBytes.appendBE32(TagImage.m4aTypeCode(cover), to: &payload)
        TagBytes.appendBE32(0, to: &payload)
        payload.append(cover)
        guard let valueAtom = MP4Atoms.atom(type: "data", payload: payload) else { return nil }
        return MP4Atoms.atom(typeBytes: coverKey, payload: valueAtom)
    }

    static func handlerAtom() -> Data? {
        var payload = Data([0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        payload.append(contentsOf: Array("mdir".utf8))
        payload.append(contentsOf: Array("appl".utf8))
        payload.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        payload.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        payload.append(0)
        return MP4Atoms.atom(type: "hdlr", payload: payload)
    }

    // MARK: - 时长

    static func duration(_ data: Data, moovChildren: [MP4Atom]) -> TimeInterval? {
        guard let mvhd = MP4Atoms.find(moovChildren, "mvhd"),
              let version = TagBytes.byte(data, at: mvhd.payloadStart) else { return nil }
        if version == 1 {
            guard let timescale = TagBytes.u32BE(data, at: mvhd.payloadStart + 20),
                  let raw = TagBytes.u64BE(data, at: mvhd.payloadStart + 24),
                  timescale > 0, raw > 0, raw != UInt64.max else { return nil }
            return Double(raw) / Double(timescale)
        }
        guard let timescale = TagBytes.u32BE(data, at: mvhd.payloadStart + 12),
              let raw = TagBytes.u32BE(data, at: mvhd.payloadStart + 16),
              timescale > 0, raw > 0, raw != 0xFFFF_FFFF else { return nil }
        return Double(raw) / Double(timescale)
    }

    // MARK: - chunk offset

    static func shiftedChunkOffsetAtom(_ data: Data, atom: MP4Atom, shift: Int) -> Data? {
        let start = atom.payloadStart
        guard atom.end - start >= 8,
              let flags = TagBytes.u32BE(data, at: start),
              let count = TagBytes.u32BE(data, at: start + 4) else { return nil }
        let isLarge = atom.isType("co64")
        let entrySize = isLarge ? 8 : 4
        guard start + 8 + count * entrySize <= atom.end else { return nil }
        var payload = Data()
        TagBytes.appendBE32(flags, to: &payload)
        TagBytes.appendBE32(count, to: &payload)
        for index in 0..<count {
            let offset = start + 8 + index * entrySize
            if isLarge {
                guard let raw = TagBytes.u64BE(data, at: offset),
                      raw <= UInt64(Int.max) else { return nil }
                let value = Int(raw) + shift
                guard value >= 0 else { return nil }
                TagBytes.appendBE64(Int64(value), to: &payload)
            } else {
                guard let raw = TagBytes.u32BE(data, at: offset) else { return nil }
                let value = raw + shift
                guard value >= 0, value <= 0xFFFF_FFFF else { return nil }
                TagBytes.appendBE32(value, to: &payload)
            }
        }
        return MP4Atoms.atom(typeBytes: atom.typeBytes, payload: payload)
    }
}
