import Foundation

/// 一个 ID3v2 帧（v2.3/v2.4）：帧头 10 字节 + payload。
struct ID3Frame: Equatable, Sendable {
    var id: String
    var statusFlags: UInt8
    var formatFlags: UInt8
    var payload: Data
}

struct ID3TagInfo: Equatable, Sendable {
    var version: UInt8
    var totalLength: Int
    /// nil = 头能读但帧区读不可靠（unsync / 扩展头 / v2.2 / 帧损坏）
    var frames: [ID3Frame]?
}

/// ID3v2 的解析与重建（纯字节逻辑，不碰文件）。
enum ID3TagCodec {
    static let managedFrameIDs: Set<String> = ["TIT2", "TPE1", "TALB", "USLT", "APIC"]
    private static let headerLength = 10

    // MARK: - 解析

    static func isTag(_ data: Data) -> Bool {
        TagBytes.matches(data, at: 0, ascii: "ID3")
    }

    static func parse(_ data: Data) -> ID3TagInfo? {
        guard isTag(data), data.count >= headerLength else { return nil }
        guard let version = TagBytes.byte(data, at: 3), version >= 2, version <= 4 else {
            return nil
        }
        guard let flags = TagBytes.byte(data, at: 5) else { return nil }

        let size: Int
        if version == 2 {
            guard let value = TagBytes.syncsafe(data, at: 6, width: 3) else { return nil }
            size = value
        } else {
            guard let value = TagBytes.syncsafe(data, at: 6, width: 4) else { return nil }
            size = value
        }
        var total = headerLength + size
        if version >= 4, flags & 0x10 != 0 { total += headerLength }
        guard total >= headerLength, total <= data.count else { return nil }

        let reliableFrames = (version == 3 || version == 4)
            && flags & 0x80 == 0
            && flags & 0x40 == 0
        let frames = reliableFrames
            ? parseFrames(data, version: version, start: headerLength, end: headerLength + size)
            : nil
        return ID3TagInfo(version: version, totalLength: total, frames: frames)
    }

    private static func parseFrames(_ data: Data, version: UInt8,
                                    start: Int, end: Int) -> [ID3Frame] {
        var frames: [ID3Frame] = []
        var offset = start
        while offset + headerLength <= end {
            guard let id = TagBytes.ascii(data, at: offset, count: 4), isFrameID(id) else {
                break
            }
            let size: Int
            if version == 4 {
                guard let value = TagBytes.syncsafe(data, at: offset + 4, width: 4) else {
                    break
                }
                size = value
            } else {
                guard let value = TagBytes.u32BE(data, at: offset + 4) else { break }
                size = value
            }
            guard size >= 0, offset + headerLength + size <= end else { break }
            guard let flags = TagBytes.u16BE(data, at: offset + 8) else { break }
            guard let payload = TagBytes.slice(
                data, (offset + headerLength)..<(offset + headerLength + size)
            ) else { break }
            frames.append(ID3Frame(id: id, statusFlags: UInt8((flags >> 8) & 0xFF),
                                   formatFlags: UInt8(flags & 0xFF), payload: payload))
            offset += headerLength + size
        }
        return frames
    }

    private static func isFrameID(_ id: String) -> Bool {
        guard id.utf8.count == 4 else { return false }
        return id.utf8.allSatisfy { ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x30 && $0 <= 0x39) }
    }

    // MARK: - 读字段

    static func text(of frame: ID3Frame) -> String? {
        guard let encoding = TagBytes.byte(frame.payload, at: 0) else { return nil }
        guard let decoded = decodeText(frame.payload, from: 1, encoding: encoding) else {
            return nil
        }
        let first = decoded.split(separator: "\u{0000}", omittingEmptySubsequences: false)
            .first.map(String.init)
        return TagBytes.cleanTextField(first)
    }

    static func lyricsText(of frame: ID3Frame) -> String? {
        guard let encoding = TagBytes.byte(frame.payload, at: 0), frame.payload.count >= 4 else {
            return nil
        }
        guard let contentStart = terminator(after: 4, in: frame.payload, encoding: encoding) else {
            return nil
        }
        guard let decoded = decodeText(frame.payload, from: contentStart, encoding: encoding) else {
            return nil
        }
        return TagBytes.cleanTextField(TagBytes.trimmingTrailingNulls(decoded))
    }

    static func picture(of frame: ID3Frame) -> (type: UInt8, data: Data)? {
        guard let encoding = TagBytes.byte(frame.payload, at: 0),
              let mimeEnd = TagBytes.firstIndex(of: 0, in: frame.payload,
                                                from: 1, to: frame.payload.count) else {
            return nil
        }
        let typeIndex = mimeEnd + 1
        guard let pictureType = TagBytes.byte(frame.payload, at: typeIndex) else { return nil }
        guard let dataStart = terminator(after: typeIndex + 1, in: frame.payload,
                                         encoding: encoding) else { return nil }
        guard let picture = TagBytes.slice(frame.payload, dataStart..<frame.payload.count),
              !picture.isEmpty else { return nil }
        return (pictureType, picture)
    }

    static func firstText(_ frames: [ID3Frame], id: String) -> String? {
        frames.first { $0.id == id }.flatMap(text(of:))
    }

    static func firstLyrics(_ frames: [ID3Frame]) -> String? {
        frames.first { $0.id == "USLT" }.flatMap(lyricsText(of:))
    }

    static func cover(_ frames: [ID3Frame]) -> Data? {
        var fallback: Data?
        for frame in frames where frame.id == "APIC" {
            guard let parsed = picture(of: frame) else { continue }
            if parsed.type == 3 { return parsed.data }
            if fallback == nil { fallback = parsed.data }
        }
        return fallback
    }

    private static func decodeText(_ payload: Data, from start: Int,
                                   encoding: UInt8) -> String? {
        guard start >= 0, start <= payload.count else { return nil }
        guard let content = TagBytes.slice(payload, start..<payload.count) else { return nil }
        switch encoding {
        case 0:
            return String(bytes: stripZeroBytes(content), encoding: .isoLatin1)
        case 1:
            return decodeUTF16(content, bigEndianHint: false)
        case 2:
            return decodeUTF16(content, bigEndianHint: true)
        case 3:
            return String(bytes: stripZeroBytes(content), encoding: .utf8)
        default:
            return nil
        }
    }

    private static func decodeUTF16(_ content: Data, bigEndianHint: Bool) -> String? {
        var bytes = Array(content)
        // 只剥完整的 16-bit NUL 码元（00 00）。按单字节剥会把以 ASCII 结尾的文本最后一个
        // 字符的高位 0 删掉（例：`…一X` → 回读成 `…一`），回读校验就会误判写回失败。
        while bytes.count >= 2, bytes[bytes.count - 1] == 0, bytes[bytes.count - 2] == 0 {
            bytes.removeLast(2)
        }
        if bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xFE {
            return String(bytes: bytes.dropFirst(2), encoding: .utf16LittleEndian)
        }
        if bytes.count >= 2, bytes[0] == 0xFE, bytes[1] == 0xFF {
            return String(bytes: bytes.dropFirst(2), encoding: .utf16BigEndian)
        }
        if bigEndianHint {
            return String(bytes: bytes, encoding: .utf16BigEndian)
        }
        return String(bytes: bytes, encoding: .utf16LittleEndian)
    }

    private static func stripZeroBytes(_ data: Data) -> [UInt8] {
        var bytes = Array(data)
        while let last = bytes.last, last == 0 { bytes.removeLast() }
        return bytes
    }

    private static func terminator(after start: Int, in payload: Data,
                                   encoding: UInt8) -> Int? {
        if encoding == 1 || encoding == 2 {
            var index = start
            while index + 1 < payload.count {
                if TagBytes.byte(payload, at: index) == 0,
                   TagBytes.byte(payload, at: index + 1) == 0 {
                    return index + 2
                }
                index += 2
            }
            return nil
        }
        guard let zero = TagBytes.firstIndex(of: 0, in: payload,
                                             from: start, to: payload.count) else {
            return nil
        }
        return zero + 1
    }

    // MARK: - 重建（统一输出 v2.3）

    /// 这次要替换的帧 ID：只有「新值非空」的受管字段才替换，空值保留文件原帧。
    static func replacedFrameIDs(_ fields: TagFieldSet) -> Set<String> {
        var ids: Set<String> = []
        if TagBytes.nullFree(fields.title) != nil { ids.insert("TIT2") }
        if TagBytes.nullFree(fields.artist) != nil { ids.insert("TPE1") }
        if TagBytes.nullFree(fields.album) != nil { ids.insert("TALB") }
        if TagBytes.nullFree(fields.lyrics) != nil { ids.insert("USLT") }
        if !(fields.coverData?.isEmpty ?? true) { ids.insert("APIC") }
        return ids
    }

    /// 可搬进新 v2.3 标签的旧帧：不被这次替换、且帧体没有压缩/加密/分组等变换。
    static func preservedFrames(from tag: ID3TagInfo, fields: TagFieldSet) -> [ID3Frame] {
        guard let frames = tag.frames else { return [] }
        let replaced = replacedFrameIDs(fields)
        return frames.filter { frame in
            !replaced.contains(frame.id) && frame.formatFlags == 0
        }
    }

    /// v2.4 帧头状态位映射到 v2.3（tag alter / file alter / read only）。
    static func v23StatusFlags(_ frame: ID3Frame, sourceVersion: UInt8) -> UInt8 {
        guard sourceVersion == 4 else { return frame.statusFlags }
        var mapped: UInt8 = 0
        if frame.statusFlags & 0x40 != 0 { mapped |= 0x80 }
        if frame.statusFlags & 0x20 != 0 { mapped |= 0x40 }
        if frame.statusFlags & 0x10 != 0 { mapped |= 0x20 }
        return mapped
    }

    static func v23Frame(id: String, statusFlags: UInt8, payload: Data) -> Data? {
        let idBytes = Array(id.utf8)
        guard idBytes.count == 4, payload.count <= 0x7FFF_FFFF else { return nil }
        var out = Data()
        out.append(contentsOf: idBytes)
        TagBytes.appendBE32(payload.count, to: &out)
        out.append(statusFlags)
        out.append(0)
        out.append(payload)
        return out
    }

    static func v23Tag(frames: [Data]) -> Data? {
        var body = Data()
        for frame in frames { body.append(frame) }
        guard body.count <= 0x0FFF_FFFF else { return nil }
        var out = Data("ID3".utf8)
        out.append(contentsOf: [0x03, 0x00, 0x00])
        out.append(contentsOf: TagBytes.syncsafeBytes(body.count))
        out.append(body)
        return out
    }

    static func textFrame(id: String, text: String) -> Data? {
        var payload = Data([0x01, 0xFF, 0xFE])
        for unit in text.utf16 {
            payload.append(UInt8(truncatingIfNeeded: unit))
            payload.append(UInt8(truncatingIfNeeded: unit >> 8))
        }
        return v23Frame(id: id, statusFlags: 0, payload: payload)
    }

    static func lyricsFrame(_ lyrics: String) -> Data? {
        var payload = Data([0x01])
        payload.append(contentsOf: Array("zho".utf8))
        payload.append(contentsOf: [0xFF, 0xFE, 0x00, 0x00])
        payload.append(contentsOf: [0xFF, 0xFE])
        for unit in lyrics.utf16 {
            payload.append(UInt8(truncatingIfNeeded: unit))
            payload.append(UInt8(truncatingIfNeeded: unit >> 8))
        }
        return v23Frame(id: "USLT", statusFlags: 0, payload: payload)
    }

    static func coverFrame(_ cover: Data) -> Data? {
        let mime = TagImage.mimeName(cover)
        var payload = Data([0x00])
        payload.append(contentsOf: Array(mime.utf8))
        payload.append(0)
        payload.append(0x03)
        payload.append(0)
        payload.append(cover)
        return v23Frame(id: "APIC", statusFlags: 0, payload: payload)
    }
}
