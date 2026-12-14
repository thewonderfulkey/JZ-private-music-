import Foundation

struct FLACBlock: Equatable, Sendable {
    var type: Int
    var payload: Data
}

struct FLACLayout: Equatable, Sendable {
    var blocks: [FLACBlock]
    var audioStart: Int
}

struct FLACComment: Equatable, Sendable {
    var key: String
    var value: String
}

/// FLAC：metadata block 链、VORBIS_COMMENT、PICTURE、STREAMINFO 时长。
enum FLACTagCodec {
    private static let maxBlocks = 4096
    static let streamInfoType = 0
    static let commentType = 4
    static let pictureType = 6
    static let frontCoverType = 3
    private static let streamInfoMinimum = 18

    static let managedCommentKeys: Set<String> = [
        "TITLE", "ARTIST", "ALBUM", "LYRICS", "UNSYNCEDLYRICS"
    ]

    static func isTag(_ data: Data) -> Bool {
        TagBytes.matches(data, at: 0, ascii: "fLaC")
    }

    static func parse(_ data: Data) -> FLACLayout? {
        guard isTag(data), data.count >= 8 else { return nil }
        var blocks: [FLACBlock] = []
        var offset = 4
        var last = false
        while !last {
            guard blocks.count < maxBlocks else { return nil }
            guard let head = TagBytes.byte(data, at: offset) else { return nil }
            last = head & 0x80 != 0
            let type = Int(head & 0x7F)
            guard let length = TagBytes.u24BE(data, at: offset + 1) else { return nil }
            guard let payload = TagBytes.slice(data, (offset + 4)..<(offset + 4 + length)) else {
                return nil
            }
            blocks.append(FLACBlock(type: type, payload: payload))
            offset += 4 + length
        }
        return FLACLayout(blocks: blocks, audioStart: offset)
    }

    static func streamInfo(_ layout: FLACLayout) -> Data? {
        guard let first = layout.blocks.first, first.type == streamInfoType,
              first.payload.count >= streamInfoMinimum else { return nil }
        return first.payload
    }

    static func duration(_ streamInfo: Data) -> TimeInterval? {
        guard streamInfo.count >= streamInfoMinimum,
              let b10 = TagBytes.byte(streamInfo, at: 10),
              let b11 = TagBytes.byte(streamInfo, at: 11),
              let b12 = TagBytes.byte(streamInfo, at: 12),
              let b13 = TagBytes.byte(streamInfo, at: 13) else { return nil }
        let sampleRate = Int(b10) << 12 | Int(b11) << 4 | Int(b12) >> 4
        guard let high = TagBytes.u32BE(streamInfo, at: 14) else { return nil }
        let totalSamples = Int(b13 & 0x0F) << 32 | high
        guard sampleRate > 0, totalSamples > 0 else { return nil }
        return Double(totalSamples) / Double(sampleRate)
    }

    static func comments(_ payload: Data)
        -> (vendor: String, pairs: [FLACComment])? {
        guard let vendorLength = TagBytes.u32LE(payload, at: 0), vendorLength >= 0,
              vendorLength <= payload.count - 4 else { return nil }
        guard let vendorData = TagBytes.slice(payload, 4..<(4 + vendorLength)) else {
            return nil
        }
        let vendor = String(decoding: vendorData, as: UTF8.self)
        var offset = 4 + vendorLength
        guard let count = TagBytes.u32LE(payload, at: offset), count >= 0,
              count <= payload.count - offset - 4 else { return nil }
        offset += 4
        var pairs: [FLACComment] = []
        for _ in 0..<count {
            guard let length = TagBytes.u32LE(payload, at: offset), length >= 0,
                  length <= payload.count - offset - 4 else { return nil }
            guard let textData = TagBytes.slice(payload, (offset + 4)..<(offset + 4 + length)) else {
                return nil
            }
            let text = String(decoding: textData, as: UTF8.self)
            if let separator = text.firstIndex(of: "=") {
                pairs.append(FLACComment(key: String(text[..<separator]),
                                         value: String(text[text.index(after: separator)...])))
            }
            offset += 4 + length
        }
        return (vendor, pairs)
    }

    static func picture(_ payload: Data) -> (type: Int, mime: String, data: Data)? {
        var offset = 0
        guard let type = TagBytes.u32BE(payload, at: offset) else { return nil }
        offset += 4
        guard let mimeLength = TagBytes.u32BE(payload, at: offset), mimeLength >= 0,
              mimeLength <= payload.count - offset - 4 else { return nil }
        offset += 4
        guard let mimeData = TagBytes.slice(payload, offset..<(offset + mimeLength)) else {
            return nil
        }
        let mime = String(decoding: mimeData, as: UTF8.self)
        offset += mimeLength
        guard let descriptionLength = TagBytes.u32BE(payload, at: offset), descriptionLength >= 0,
              descriptionLength <= payload.count - offset - 4 else { return nil }
        offset += 4
        guard offset + descriptionLength <= payload.count else { return nil }
        offset += descriptionLength
        guard offset + 16 <= payload.count else { return nil }
        offset += 16
        guard let dataLength = TagBytes.u32BE(payload, at: offset), dataLength >= 0,
              dataLength <= payload.count - offset - 4 else { return nil }
        offset += 4
        guard let data = TagBytes.slice(payload, offset..<(offset + dataLength)) else {
            return nil
        }
        return (type, mime, data)
    }

    static func isFrontCover(_ payload: Data) -> Bool {
        guard let parsed = picture(payload) else { return false }
        return parsed.type == frontCoverType
    }

    static func imageData(_ payload: Data) -> Data? {
        picture(payload)?.data
    }

    static func vorbisComment(vendor: String, pairs: [FLACComment]) -> Data? {
        let vendorBytes = Array(vendor.utf8)
        guard vendorBytes.count <= 0x7FFF_FFFF, pairs.count <= 0x7FFF_FFFF else { return nil }
        var out = Data()
        TagBytes.appendLE32(vendorBytes.count, to: &out)
        out.append(contentsOf: vendorBytes)
        TagBytes.appendLE32(pairs.count, to: &out)
        for pair in pairs {
            let text = Array("\(pair.key)=\(pair.value)".utf8)
            guard text.count <= 0x7FFF_FFFF else { return nil }
            TagBytes.appendLE32(text.count, to: &out)
            out.append(contentsOf: text)
        }
        guard out.count <= 0x0FFF_FFFF else { return nil }
        return out
    }

    static func pictureBlock(_ cover: Data) -> Data? {
        let mimeBytes = Array(TagImage.mimeName(cover).utf8)
        var out = Data()
        TagBytes.appendBE32(frontCoverType, to: &out)
        TagBytes.appendBE32(mimeBytes.count, to: &out)
        out.append(contentsOf: mimeBytes)
        TagBytes.appendBE32(0, to: &out)
        TagBytes.appendBE32(0, to: &out)
        TagBytes.appendBE32(0, to: &out)
        TagBytes.appendBE32(24, to: &out)
        TagBytes.appendBE32(0, to: &out)
        TagBytes.appendBE32(cover.count, to: &out)
        out.append(cover)
        guard out.count <= 0x0FFF_FFFF else { return nil }
        return out
    }

    static func commentKey(for fields: TagFieldSet) -> Set<String> {
        var keys: Set<String> = []
        if TagBytes.nullFree(fields.title) != nil { keys.insert("TITLE") }
        if TagBytes.nullFree(fields.artist) != nil { keys.insert("ARTIST") }
        if TagBytes.nullFree(fields.album) != nil { keys.insert("ALBUM") }
        if TagBytes.nullFree(fields.lyrics) != nil {
            keys.insert("LYRICS")
            keys.insert("UNSYNCEDLYRICS")
        }
        return keys
    }
}
