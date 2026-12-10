import Foundation











enum PlaybackCacheRules {


    static let enabled = true


    static let key = "playback_cache_limit"
    static let defaultLimit = 50
    static let minLimit = 5
    static let maxLimit = 300







    static let durationToleranceSec: Double = 1.5





    static let durationMismatchSec: Double = 2.0


    static let cacheDurationToleranceSec: Double = 1.5


    static let averageSongBytes: Int64 = 9_600_000

    static func clampLimit(_ n: Int) -> Int {
        min(max(n, minLimit), maxLimit)
    }

    static func estimatedMB(limit: Int) -> Int {
        Int(averageSongBytes * Int64(clampLimit(limit)) / 1_000_000)
    }




    static func fileBase(songID: String) -> String {
        "p_" + String(fnv1a(songID), radix: 16)
    }








    static func fileExtension(container: String, format: String) -> String {
        switch container.lowercased() {
        case "mp3": return "mp3"
        case "m4a", "mp4", "aac": return "m4a"
        case "flac": return "flac"
        case "wav": return "wav"
        case "ogg", "opus": return "ogg"
        default:
            let f = format.lowercased()
            return isPlayableExtension(f) ? f : "mp3"
        }
    }


    static func isPlayableExtension(_ ext: String) -> Bool {
        ["mp3", "m4a", "mp4", "aac", "flac", "wav", "ogg", "opus", "aif", "aiff", "caf"]
            .contains(ext.lowercased())
    }






    static func isCacheBackedLocalSource(_ backendName: String) -> Bool {
        backendName == "播放缓存"
    }



    static func isDownloadedLocalSource(_ backendName: String) -> Bool {
        backendName == "本地文件"
    }


    static let maxCachedFileFallbacks = 1


    enum DurationGate: Equatable {
        case match(Double)
        case mismatch(Double)
        case unverified
    }

    static func gate(candidate: Double?, expected: Double,
                     tolerance: Double = durationToleranceSec) -> DurationGate {
        guard let c = candidate, c.isFinite, c > 1 else { return .unverified }


        guard expected.isFinite, expected >= 60, expected <= 15 * 60 else { return .unverified }
        let diff = abs(c - expected)
        if diff <= tolerance { return .match(c) }

        return diff > durationMismatchSec ? .mismatch(diff) : .unverified
    }




    static func sameFile(oldBytes: Int64, newBytes: Int64,
                         oldHash: String?, newHash: String?) -> Bool {
        let hasBytes = oldBytes > 0 && newBytes > 0
        let hasHash = !(oldHash ?? "").isEmpty && !(newHash ?? "").isEmpty
        guard hasBytes || hasHash else { return false }
        if hasBytes && oldBytes != newBytes { return false }
        if hasHash && oldHash != newHash { return false }
        return true
    }









    static func canResume(partBytes: Int64, partHash: String?,
                          newHash: String?, newBytes: Int64) -> Bool {
        guard partBytes > 0 else { return false }
        guard let ph = partHash, !ph.isEmpty else { return false }
        guard let nh = newHash, !nh.isEmpty else { return false }
        guard ph == nh else { return false }
        if newBytes > 0, partBytes > newBytes { return false }
        return true
    }







    static func victims(orderedByCachedAt: [(id: String, cachedAt: Date)],
                        limit: Int, keeping: String) -> [String] {
        let keepingPresent = orderedByCachedAt.contains { $0.id == keeping }
        let allowedOthers = max(0, limit - (keepingPresent ? 1 : 0))
        let others = orderedByCachedAt.filter { $0.id != keeping }
        guard others.count > allowedOthers else { return [] }
        return others.prefix(others.count - allowedOthers).map { $0.id }
    }


    static func contentType(container: String, format: String) -> String {
        switch container.lowercased() {
        case "mp3": return "public.mp3"
        case "m4a": return "public.mpeg-4-audio"
        case "flac": return "org.xiph.flac"
        case "wav": return "com.microsoft.waveform-audio"
        case "ogg": return "org.xiph.ogg"
        default:
            return format.lowercased() == "m4a" ? "public.mpeg-4-audio" : "public.audio"
        }
    }


    static func fnv1a(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 {
            h ^= UInt64(b)
            h = h &* 0x0000_0100_0000_01b3
        }
        return h
    }
}









enum LocalAudioFacts {

    struct Facts {

        let container: String

        let durationSec: Double?
    }


    static func facts(url: URL) -> Facts {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return Facts(container: "unknown", durationSec: nil)
        }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 262_144), !head.isEmpty else {
            return Facts(container: "unknown", durationSec: nil)
        }
        let sniffed = StreamVerifier.sniffHead([UInt8](head.prefix(16)))
        let secs = MediaIndexRules.duration(head: head, container: sniffed, totalBytes: 0)
        return Facts(container: sniffed, durationSec: secs)
    }


    static func duration(url: URL) -> Double? {
        facts(url: url).durationSec
    }
}






enum MediaIndexRules {


    static func duration(head: Data, container: String, totalBytes: Int64) -> Double? {
        let b = [UInt8](head)
        guard b.count >= 16 else { return nil }
        switch container.lowercased() {
        case "flac": return flac(b)
        case "m4a": return m4a(b)
        case "mp3": return mp3(b)
        default:
            if flac(b) != nil { return flac(b) }
            if m4a(b) != nil { return m4a(b) }
            return mp3(b)
        }
    }



    private static func flac(_ b: [UInt8]) -> Double? {
        guard b.count >= 42, b[0] == 0x66, b[1] == 0x4C, b[2] == 0x61, b[3] == 0x43 else { return nil }

        let type = b[4] & 0x7F
        guard type == 0 else { return nil }
        let info = 8
        guard b.count >= info + 18 else { return nil }

        var acc: UInt64 = 0
        for i in 0..<8 { acc = (acc << 8) | UInt64(b[info + 10 + i]) }
        let sampleRate = Double((acc >> 44) & 0xFFFFF)
        let totalSamples = acc & 0x0000_000F_FFFF_FFFF
        guard sampleRate > 0, totalSamples > 0 else { return nil }
        return Double(totalSamples) / sampleRate
    }



    private static func m4a(_ b: [UInt8]) -> Double? {
        guard b.count >= 16, b[4] == 0x66, b[5] == 0x74, b[6] == 0x79, b[7] == 0x70 else { return nil }
        var i = 0
        while i + 8 <= b.count {
            let size = Int(be32(b, i))
            let type = String(bytes: b[(i + 4)..<(i + 8)], encoding: .ascii) ?? ""
            if size < 8 { return nil }
            if type == "moov" {
                return mvhd(in: b, from: i + 8, to: min(i + size, b.count))
            }
            if type == "mdat" { return nil }
            i += size
        }
        return nil
    }

    private static func mvhd(in b: [UInt8], from: Int, to: Int) -> Double? {
        var i = from
        while i + 8 <= to {
            let size = Int(be32(b, i))
            let type = String(bytes: b[(i + 4)..<(i + 8)], encoding: .ascii) ?? ""
            if size < 8 { return nil }
            if type == "mvhd", i + 8 + 4 <= to {
                let version = b[i + 8]
                let p = i + 12
                if version == 1 {
                    guard p + 28 <= to else { return nil }
                    let timescale = Double(be32(b, p + 16))
                    let durHi = UInt64(be32(b, p + 20))
                    let durLo = UInt64(be32(b, p + 24))
                    let dur = (durHi << 32) | durLo
                    guard timescale > 0, dur > 0 else { return nil }
                    return Double(dur) / timescale
                } else {
                    guard p + 16 <= to else { return nil }
                    let timescale = Double(be32(b, p + 8))
                    let dur = Double(be32(b, p + 12))
                    guard timescale > 0, dur > 0 else { return nil }
                    return dur / timescale
                }
            }
            if type == "trak" || type == "udta" || type == "meta" { return nil }
            i += size
        }
        return nil
    }



    private static let mpeg1L3: [Int] = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
    private static let mpeg2L3: [Int] = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
    private static let sampleRates: [[Int]] = [[44100, 48000, 32000],
                                               [22050, 24000, 16000],
                                               [11025, 12000, 8000]]

    private static func mp3(_ b: [UInt8]) -> Double? {
        var i = 0
        if b.count > 10, b[0] == 0x49, b[1] == 0x44, b[2] == 0x33 {
            let sz = (Int(b[6] & 0x7F) << 21) | (Int(b[7] & 0x7F) << 14)
                | (Int(b[8] & 0x7F) << 7) | Int(b[9] & 0x7F)
            i = 10 + sz
            if (b[5] & 0x10) != 0 { i += 10 }
        }
        guard i >= 0, i < b.count else { return nil }
        while i + 4 < b.count {
            if b[i] == 0xFF && (b[i + 1] & 0xE0) == 0xE0 {
                let v = (b[i + 1] >> 3) & 0x03
                let layer = (b[i + 1] >> 1) & 0x03
                let brIdx = Int((b[i + 2] >> 4) & 0x0F)
                let srIdx = Int((b[i + 2] >> 2) & 0x03)
                let mono = ((b[i + 3] >> 6) & 0x03) == 3
                if layer == 1, brIdx > 0, brIdx < 15, srIdx < 3, v != 1 {
                    let mpeg1 = v == 3
                    let side = mpeg1 ? (mono ? 17 : 32) : (mono ? 9 : 17)
                    let xing = i + 4 + side
                    if xing + 12 <= b.count {
                        let tag = String(bytes: b[xing..<(xing + 4)], encoding: .ascii) ?? ""
                        if tag == "Xing" || tag == "Info" {
                            let flags = be32(b, xing + 4)
                            if flags & 1 != 0 {
                                let frames = Double(be32(b, xing + 8))
                                let sr = Double(sampleRates[mpeg1 ? 0 : (v == 2 ? 1 : 2)][srIdx])
                                let spf = mpeg1 ? 1152.0 : 576.0
                                guard frames > 0, sr > 0 else { return nil }
                                return frames * spf / sr
                            }
                        }
                    }
                    return nil
                }
            }
            i += 1
        }
        return nil
    }

    private static func be32(_ b: [UInt8], _ i: Int) -> UInt32 {
        guard i + 4 <= b.count else { return 0 }
        return (UInt32(b[i]) << 24) | (UInt32(b[i + 1]) << 16)
            | (UInt32(b[i + 2]) << 8) | UInt32(b[i + 3])
    }
}
