import Foundation

struct MPEGFrameInfo: Equatable, Sendable {
    var version: Int
    var layer: Int
    var bitrate: Int
    var sampleRate: Int
    var channelMode: Int
    var frameLength: Int
    var samplesPerFrame: Int
}

/// MP3 音频帧头（时长估算用）：CBR 回落 + Xing/Info 帧数优先。
enum MPEGFrame {
    private static let scanSpan = 4096

    private static let bitratesMPEG1: [[Int]] = [
        [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448],
        [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384],
        [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
    ]
    private static let bitratesMPEG2: [[Int]] = [
        [0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256],
        [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
        [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
    ]
    private static let sampleRatesMPEG1 = [44100, 48000, 32000]
    private static let sampleRatesMPEG2 = [22050, 24000, 16000]
    private static let sampleRatesMPEG25 = [11025, 12000, 8000]

    static func firstFrame(_ data: Data, in range: Range<Int>)
        -> (offset: Int, info: MPEGFrameInfo)? {
        guard range.count >= 4 else { return nil }
        let lastCandidate = min(range.upperBound - 4, range.lowerBound + scanSpan)
        var offset = range.lowerBound
        while offset <= lastCandidate {
            if let frame = frameInfo(data, at: offset, in: range) {
                let next = offset + frame.frameLength
                if next + 4 <= range.upperBound {
                    if frameInfo(data, at: next, in: range) != nil {
                        return (offset, frame)
                    }
                    offset += 1
                    continue
                }
                return (offset, frame)
            }
            offset += 1
        }
        return nil
    }

    static func frameInfo(_ data: Data, at offset: Int, in range: Range<Int>) -> MPEGFrameInfo? {
        guard offset >= range.lowerBound, offset + 4 <= range.upperBound else { return nil }
        guard TagBytes.byte(data, at: offset) == 0xFF else { return nil }
        guard let first = TagBytes.byte(data, at: offset + 1) else { return nil }
        guard first & 0xE0 == 0xE0 else { return nil }
        let versionBits = (Int(first) >> 3) & 0x03
        let layerBits = (Int(first) >> 1) & 0x03
        guard versionBits != 1, layerBits != 0 else { return nil }
        guard let second = TagBytes.byte(data, at: offset + 2),
              let third = TagBytes.byte(data, at: offset + 3) else { return nil }
        let bitrateIndex = (Int(second) >> 4) & 0x0F
        let sampleRateIndex = (Int(second) >> 2) & 0x03
        guard bitrateIndex >= 1, bitrateIndex <= 14, sampleRateIndex <= 2 else { return nil }
        let padding = (Int(second) >> 1) & 0x01
        let channelMode = (Int(third) >> 6) & 0x03

        let version = versionBits == 3 ? 1 : (versionBits == 2 ? 2 : 25)
        let layer = 4 - layerBits
        let tableIndex = layer - 1
        let bitrates = version == 1 ? bitratesMPEG1 : bitratesMPEG2
        guard tableIndex >= 0, tableIndex < bitrates.count else { return nil }
        let bitrate = bitrates[tableIndex][bitrateIndex]
        guard bitrate > 0 else { return nil }
        let sampleTable = version == 1
            ? sampleRatesMPEG1
            : (version == 2 ? sampleRatesMPEG2 : sampleRatesMPEG25)
        let sampleRate = sampleTable[sampleRateIndex]
        guard sampleRate > 0 else { return nil }

        let isLayer1 = layer == 1
        let coefficient = isLayer1 ? 12 : (version == 1 ? 144 : 72)
        let frameLength = coefficient * bitrate * 1000 / sampleRate + padding
        guard frameLength > 0 else { return nil }
        let samplesPerFrame = isLayer1 ? 384 : (layer == 2 ? 1152 : (version == 1 ? 1152 : 576))
        return MPEGFrameInfo(version: version, layer: layer, bitrate: bitrate,
                             sampleRate: sampleRate, channelMode: channelMode,
                             frameLength: frameLength, samplesPerFrame: samplesPerFrame)
    }

    static func duration(_ data: Data, in range: Range<Int>) -> TimeInterval? {
        guard let first = firstFrame(data, in: range) else { return nil }
        if let frames = frameCount(data, frameOffset: first.offset, info: first.info) {
            return Double(frames * first.info.samplesPerFrame) / Double(first.info.sampleRate)
        }
        let bitsPerSecond = first.info.bitrate * 1000
        guard bitsPerSecond > 0 else { return nil }
        return Double(range.count) * 8.0 / Double(bitsPerSecond)
    }

    private static func frameCount(_ data: Data, frameOffset: Int,
                                   info: MPEGFrameInfo) -> Int? {
        guard info.layer == 3 else { return nil }
        let sideInfo: Int
        if info.version == 1 {
            sideInfo = info.channelMode == 3 ? 17 : 32
        } else {
            sideInfo = info.channelMode == 3 ? 17 : 9
        }
        let xingOffset = frameOffset + 4 + sideInfo
        guard TagBytes.matches(data, at: xingOffset, ascii: "Xing")
                || TagBytes.matches(data, at: xingOffset, ascii: "Info") else {
            return nil
        }
        guard let flags = TagBytes.u32BE(data, at: xingOffset + 4) else { return nil }
        guard flags & 0x01 != 0, let count = TagBytes.u32BE(data, at: xingOffset + 8),
              count > 0 else { return nil }
        return count
    }
}
