import Foundation

/// 写回解析/重建共用的字节原语：大端、小端、ID3 syncsafe、边界安全切片。
///
/// offset 一律是「相对 Data 首字节」的偏移；内部加 `startIndex`，
/// 所以传进来的是切片也安全（`Data` 切片不保证 `startIndex == 0`）。
enum TagBytes {
    // MARK: - 读

    static func byte(_ data: Data, at offset: Int) -> UInt8? {
        guard offset >= 0, offset < data.count else { return nil }
        return data[data.startIndex + offset]
    }

    static func bytes(_ data: Data, at offset: Int, count: Int) -> [UInt8]? {
        guard offset >= 0, count >= 0, offset <= data.count - count else { return nil }
        let start = data.startIndex + offset
        return Array(data[start..<(start + count)])
    }

    static func slice(_ data: Data, _ range: Range<Int>) -> Data? {
        guard range.lowerBound >= 0, range.upperBound <= data.count,
              range.lowerBound <= range.upperBound else { return nil }
        let start = data.startIndex + range.lowerBound
        let end = data.startIndex + range.upperBound
        return Data(data[start..<end])
    }

    static func equalSlice(_ left: Data, _ leftRange: Range<Int>,
                           _ right: Data, _ rightRange: Range<Int>) -> Bool {
        guard leftRange.count == rightRange.count,
              leftRange.lowerBound >= 0, rightRange.lowerBound >= 0,
              leftRange.upperBound <= left.count, rightRange.upperBound <= right.count else {
            return false
        }
        let leftStart = left.startIndex + leftRange.lowerBound
        let rightStart = right.startIndex + rightRange.lowerBound
        return left[leftStart..<(leftStart + leftRange.count)]
            .elementsEqual(right[rightStart..<(rightStart + rightRange.count)])
    }

    static func u16BE(_ data: Data, at offset: Int) -> Int? {
        guard let high = byte(data, at: offset), let low = byte(data, at: offset + 1) else {
            return nil
        }
        return Int(high) << 8 | Int(low)
    }

    static func u24BE(_ data: Data, at offset: Int) -> Int? {
        guard let a = byte(data, at: offset), let b = byte(data, at: offset + 1),
              let c = byte(data, at: offset + 2) else { return nil }
        return Int(a) << 16 | Int(b) << 8 | Int(c)
    }

    static func u32BE(_ data: Data, at offset: Int) -> Int? {
        guard let a = byte(data, at: offset), let b = byte(data, at: offset + 1),
              let c = byte(data, at: offset + 2), let d = byte(data, at: offset + 3) else {
            return nil
        }
        return Int(a) << 24 | Int(b) << 16 | Int(c) << 8 | Int(d)
    }

    static func u64BE(_ data: Data, at offset: Int) -> UInt64? {
        guard let high = u32BE(data, at: offset), let low = u32BE(data, at: offset + 4) else {
            return nil
        }
        return UInt64(high) << 32 | UInt64(low)
    }

    static func u32LE(_ data: Data, at offset: Int) -> Int? {
        guard let a = byte(data, at: offset), let b = byte(data, at: offset + 1),
              let c = byte(data, at: offset + 2), let d = byte(data, at: offset + 3) else {
            return nil
        }
        return Int(d) << 24 | Int(c) << 16 | Int(b) << 8 | Int(a)
    }

    /// ID3 syncsafe（每个字节最高位必须为 0）；width = 3（v2.2 标签头）或 4。
    static func syncsafe(_ data: Data, at offset: Int, width: Int) -> Int? {
        guard width == 3 || width == 4 else { return nil }
        var value = 0
        for index in 0..<width {
            guard let raw = byte(data, at: offset + index) else { return nil }
            guard raw & 0x80 == 0 else { return nil }
            value = value << 7 | Int(raw & 0x7F)
        }
        return value
    }

    static func ascii(_ data: Data, at offset: Int, count: Int) -> String? {
        guard let raw = bytes(data, at: offset, count: count) else { return nil }
        return String(bytes: raw, encoding: .ascii)
    }

    static func matches(_ data: Data, at offset: Int, ascii text: String) -> Bool {
        let expected = Array(text.utf8)
        guard offset >= 0, let raw = bytes(data, at: offset, count: expected.count) else {
            return false
        }
        return raw == expected
    }

    static func firstIndex(of byteValue: UInt8, in data: Data,
                            from start: Int, to end: Int) -> Int? {
        guard start >= 0, end <= data.count, start <= end else { return nil }
        var index = start
        while index < end {
            if byte(data, at: index) == byteValue { return index }
            index += 1
        }
        return nil
    }

    // MARK: - 写

    static func appendBE16(_ value: Int, to data: inout Data) {
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8(value & 0xFF))
    }

    static func appendBE24(_ value: Int, to data: inout Data) {
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8(value & 0xFF))
    }

    static func appendBE32(_ value: Int, to data: inout Data) {
        data.append(UInt8((value >> 24) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8(value & 0xFF))
    }

    static func appendBE64(_ value: Int64, to data: inout Data) {
        var remaining = UInt64(bitPattern: value)
        var buffer: [UInt8] = []
        buffer.reserveCapacity(8)
        for _ in 0..<8 {
            buffer.append(UInt8(remaining & 0xFF))
            remaining >>= 8
        }
        data.append(contentsOf: buffer.reversed())
    }

    static func appendLE32(_ value: Int, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    static func syncsafeBytes(_ value: Int) -> [UInt8] {
        let clamped = max(0, min(value, 0x0FFF_FFFF))
        return [
            UInt8((clamped >> 21) & 0x7F),
            UInt8((clamped >> 14) & 0x7F),
            UInt8((clamped >> 7) & 0x7F),
            UInt8(clamped & 0x7F)
        ]
    }

    static func be32Bytes(_ value: Int) -> [UInt8] {
        [
            UInt8((value >> 24) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF)
        ]
    }

    // MARK: - 文本

    /// 去掉尾部 NUL（ID3 文本帧、MP4 文本值都可能带）。
    static func trimmingTrailingNulls(_ text: String) -> String {
        var result = text
        while result.last == "\u{0000}" { result.removeLast() }
        return result
    }

    static func cleanTextField(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let cleaned = trimmingTrailingNulls(raw.replacingOccurrences(of: "\u{0000}", with: ""))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    static func nullFree(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let cleaned = raw.replacingOccurrences(of: "\u{0000}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}
