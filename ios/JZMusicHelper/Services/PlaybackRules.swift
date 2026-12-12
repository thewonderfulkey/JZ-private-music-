import Foundation

/// 取流失败的两类原因。决定「换下一首」还是「停在这首等网」。
enum PlaybackFailureKind: Sendable, Equatable {
    case offline
    case noSource
}









enum PlayMode: String, Codable, CaseIterable, Sendable {
    case singleLoop
    case listLoop
    case shuffle
    case heartbeat


    var displayName: String {
        switch self {
        case .singleLoop: return "单曲循环"
        case .listLoop: return "列表循环"
        case .shuffle: return "随机播放"
        case .heartbeat: return "心动模式"
        }
    }


    var symbolName: String {
        switch self {
        case .singleLoop: return "repeat.1"
        case .listLoop: return "repeat"
        case .shuffle: return "shuffle"
        case .heartbeat: return "sparkles"
        }
    }


    func cycled() -> PlayMode {
        switch self {
        case .singleLoop: return .listLoop
        case .listLoop: return .shuffle
        case .shuffle: return .heartbeat
        case .heartbeat: return .singleLoop
        }
    }
}






enum PlaybackRules {


    static let autoSkipLimit = 3






    static let durationToleranceSec: Double = 25










    static func nextIndex(count: Int,
                          current: Int,
                          mode: PlayMode,
                          randomIn: (Range<Int>) -> Int) -> Int? {
        guard count > 0 else { return nil }
        switch mode {
        case .singleLoop:
            return min(max(current, 0), count - 1)
        case .listLoop:
            guard current >= 0 else { return 0 }
            return (current + 1) % count
        case .shuffle:
            if count == 1 { return 0 }
            var pick = randomIn(0..<count)

            if pick == current {
                pick = (pick + 1) % count
            }
            return pick
        case .heartbeat:
            let next = current + 1
            return next < count ? next : nil
        }
    }


    static func previousIndex(count: Int,
                              current: Int,
                              mode: PlayMode,
                              randomIn: (Range<Int>) -> Int) -> Int? {
        guard count > 0 else { return nil }
        switch mode {
        case .singleLoop:
            return min(max(current, 0), count - 1)
        case .listLoop:
            guard current >= 0 else { return count - 1 }
            return (current - 1 + count) % count
        case .shuffle:
            return nextIndex(count: count, current: current, mode: .shuffle, randomIn: randomIn)
        case .heartbeat:
            let prev = current - 1
            return prev >= 0 ? prev : nil
        }
    }


    static func durationMismatch(actual: Double, expected: Double) -> Bool {
        guard actual.isFinite, expected > 0, actual > 0 else { return false }
        return abs(actual - expected) > durationToleranceSec
    }


    static func shouldStopAfterSkips(_ consecutiveSkips: Int) -> Bool {
        consecutiveSkips >= autoSkipLimit
    }





    static func shouldReuseCurrentSong(currentID: String?, targetID: String,
                                       hasLoadedItem: Bool, hasError: Bool) -> Bool {
        guard let currentID, !currentID.isEmpty, !targetID.isEmpty else { return false }
        return currentID == targetID && hasLoadedItem && !hasError
    }


    static func shouldStopAfterSkips(_ consecutiveSkips: Int, limit: Int) -> Bool {
        consecutiveSkips >= max(1, limit)
    }

    /// 取流失败后到底该不该换下一首。
    ///
    /// 2026-12-12 真机：连着 7 首各等 22 秒，然后每首都自动跳到下一首——用户看到的是
    /// “明明有歌却跳过了”。根因是把「此刻没网」当成「这首歌没源」。
    /// 规则：
    /// - 没网：换歌没意义，停在这首等网回来；
    /// - 用户亲手点的那首：不替他做决定，停在这首并给重试；
    /// - 只有自动续播、且确实连续多首没源时才跳。
    static func shouldAdvanceAfterFailure(kind: PlaybackFailureKind,
                                          userInitiated: Bool,
                                          consecutiveSkips: Int,
                                          limit: Int) -> Bool {
        if kind == .offline { return false }
        if userInitiated { return false }
        return !shouldStopAfterSkips(consecutiveSkips, limit: limit)
    }

    /// 没网/超时时的重试节奏（秒）；次数用完就停，交给用户点播放。
    static let networkRetryDelays: [TimeInterval] = [2, 5, 10, 20]






    static func isCurrentLoad(token: Int, currentToken: Int) -> Bool {
        token == currentToken
    }







    static func shouldPauseBeforeSwitch(hasLoadedItem: Bool) -> Bool {
        hasLoadedItem
    }






    static let maxSameSongSwitches = 3


    static func skipMessage(_ consecutiveSkips: Int) -> String {
        skipMessage(consecutiveSkips, limit: autoSkipLimit)
    }

    static func skipMessage(_ consecutiveSkips: Int, limit: Int) -> String {
        if shouldStopAfterSkips(consecutiveSkips, limit: limit) {
            return "连着 \(consecutiveSkips) 首都没有可用的播放源，先停在这里。换个关键词，或稍后再试。"
        }
        return "这首暂时没有可用的播放源，已跳到下一首（第 \(consecutiveSkips) 首）"
    }
}










enum PlaybackQualityRules {


    static let maxKbps: Int64 = 320



    static var losslessFloorKbps: Int64 { QualityFacts.losslessFloorKbps }


    static func isPlayable(_ src: StreamSource) -> Bool {
        let fmt = src.format.lowercased()
        if fmt.contains("flac") || fmt.contains("wav") || fmt.contains("ape") { return false }
        if src.quality == .lossless { return false }
        if src.kbps >= losslessFloorKbps { return false }
        return true
    }






    static let minPlausibleKbps: Int64 = 32


    static func isPlaceholder(_ src: StreamSource, songDurationSec: Int) -> Bool {
        guard src.totalBytes > 0 else { return false }
        let kb = QualityFacts.kbps(src.totalBytes, songDurationSec)
        if kb > 0, kb < minPlausibleKbps { return true }


        let sizeWindow = (150_000...210_000).contains(src.totalBytes)
        return sizeWindow && (kb == 0 || kb < 96)
    }





    static func fingerprint(totalBytes: Int64, durationSec: Int) -> String {
        "\(totalBytes)-\(durationSec)"
    }






    static let allowsLosslessPlayback = true





    static func isUsable(_ src: StreamSource, songDurationSec: Int,
                         allowLossless: Bool = false) -> Bool {
        guard !src.url.isEmpty else { return false }
        if StreamEncryptionRules.isEncrypted(src.url) { return false }
        if isPlaceholder(src, songDurationSec: songDurationSec) { return false }
        // 先过「这份文件合不合理」：MP3 不可能 5300kbps、94MB 不可能是 142 秒的歌。
        // 这条闸以前没有，2026-12-12 真机上 妖狐酷我 MP3 5300kbps/11843s 就是这样混进来的：
        // 探针解不出时长 → unverified → 直接起播 → 卡 9 秒 → 自动跳下一首。
        guard PlaybackSourceSanity.isPlausible(src, songDurationSec: songDurationSec) else {
            return false
        }
        if isPlayable(src) { return true }
        guard allowLossless, allowsLosslessPlayback else { return false }
        return PlaybackSourceSanity.isTrueLossless(src)
    }



    static func isBetter(_ a: StreamSource, than b: StreamSource?) -> Bool {
        guard isPlayable(a) else { return false }
        guard let b else { return true }
        guard isPlayable(b) else { return true }
        if a.kbps != b.kbps { return a.kbps > b.kbps }
        return a.directId && !b.directId
    }



    static func isTopTier(_ src: StreamSource) -> Bool { src.kbps >= 296 }


    static let label = "高品 320k（无损仅下载）"






    static func originTag(_ src: StreamSource) -> String? {
        switch src.backendName {
        case "播放缓存": return "缓存"
        case "预取源": return "预取"
        case "心动缓存": return "心动缓存"
        case "本地文件": return "本地"
        default: return nil
        }
    }
}






/// 「这份文件配不配当这首歌」的体积/码率常识闸。
///
/// 探针（`PlaybackCache.probe`）解不出时长时会返回 `unverified`，旧代码把 unverified 当成“通过”，
/// 于是 94MB / 142s（≈5300kbps）的 MP3 也能起播，播 9 秒必卡，然后被当成“这首没源”跳走。
/// 这里只用两个与网络无关的事实：容器有物理上限、体积反推的平均码率有上限。
enum PlaybackSourceSanity {

    /// MP3 的物理上限是 320kbps；留 20% 给容器/上报误差。
    static let mp3MaxKbps: Int64 = 384
    /// AAC/M4A 常见上限 320kbps，留同样的余量。
    static let lossyMaxKbps: Int64 = 400
    /// 无损（FLAC/WAV/ALAC）给到 Hi-Res 的余量。
    static let losslessMaxKbps: Int64 = 6000
    /// 无损档最低也要有 500kbps 才像真的（低于这个数的“无损”实际是 320k 冒充）。
    static let losslessFloorKbps: Int64 = 500

    static func isLosslessContainer(_ format: String) -> Bool {
        let f = format.lowercased()
        return f.contains("flac") || f.contains("wav") || f.contains("aiff")
            || f.contains("alac") || f.contains("ape")
    }

    static func isMP3(_ format: String) -> Bool {
        format.lowercased().contains("mp3")
    }

    /// 该容器下“自报码率”和“体积反推码率”的上限。
    static func ceilingKbps(format: String, quality: QualityLevel) -> Int64 {
        if isMP3(format) { return mp3MaxKbps }
        if isLosslessContainer(format) { return losslessMaxKbps }
        if quality == .lossless, !format.isEmpty { return losslessMaxKbps }
        return lossyMaxKbps
    }

    static func isPlausible(_ src: StreamSource, songDurationSec: Int) -> Bool {
        let ceiling = ceilingKbps(format: src.format, quality: src.quality)
        if src.kbps > 0, src.kbps > ceiling { return false }
        // 平台给的时长 <60s 多半是垃圾值（PlaybackAdmissionRules 也只把它当参考）：
        // 拿 12s 去反推 10MB 的文件会说 6666kbps，把一首好歌误杀。体积闸只对可信时长生效。
        guard src.totalBytes > 0, songDurationSec >= 60 else { return true }
        let implied = src.totalBytes * 8 / Int64(songDurationSec) / 1000
        return implied <= ceiling
    }

    /// 真无损：容器必须是能装无损的，且码率落在无损区间（未知码率按“可能是”放行）。
    static func isTrueLossless(_ src: StreamSource) -> Bool {
        let format = src.format.lowercased()
        let containerOK = isLosslessContainer(format)
            || (src.quality == .lossless && !isMP3(format) && !format.contains("aac")
                && !format.contains("ogg") && !format.contains("wma"))
        guard containerOK else { return false }
        return src.kbps == 0 || (losslessFloorKbps...losslessMaxKbps).contains(src.kbps)
    }
}


enum StreamEncryptionRules {

    static func isEncrypted(_ url: String) -> Bool {
        let lower = url.lowercased()
        if lower.contains(".mgg") { return true }
        return ["/o4m", "/o6m", "/o8m"].contains { lower.contains($0) }
    }
}






enum BackendHealthRules {


    static func cooldownSeconds(apiCode: Int?, message: String, httpStatus: Int?) -> TimeInterval? {
        if let code = apiCode {
            switch code {
            case 403: return 900
            case 110001: return 300
            case 429: return 300
            case 503: return 120
            default: break
            }
        }
        if let status = httpStatus, status == 403 || status == 429 { return 300 }
        let m = message.lowercased()
        if m.contains("频繁") || m.contains("风控") || m.contains("屏蔽") || m.contains("too many") {
            return 900
        }
        return nil
    }


    static func isCoolingDown(blockedUntil: TimeInterval?, now: TimeInterval) -> Bool {
        guard let until = blockedUntil else { return false }
        return until > now
    }
}


final class BackendHealth: @unchecked Sendable {

    static let shared = BackendHealth()

    private let lock = NSLock()
    private var blockedUntil: [String: TimeInterval] = [:]
    private let defaultsKey = "jz_backend_cooldown_v1"

    private init() {
        if let saved = UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Double] {
            blockedUntil = saved
        }
    }

    func isCoolingDown(_ name: String, now: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let until = blockedUntil[name] else { return false }
        if until <= now {
            blockedUntil[name] = nil
            return false
        }
        return true
    }

    func remaining(_ name: String, now: TimeInterval = Date().timeIntervalSince1970) -> TimeInterval {
        lock.lock()
        defer { lock.unlock() }
        guard let until = blockedUntil[name], until > now else { return 0 }
        return until - now
    }

    func block(_ name: String, seconds: TimeInterval,
               now: TimeInterval = Date().timeIntervalSince1970) {
        guard seconds > 0 else { return }
        lock.lock()
        blockedUntil[name] = now + seconds
        let snapshot = blockedUntil
        lock.unlock()
        UserDefaults.standard.set(snapshot, forKey: defaultsKey)
    }


    func clear(_ name: String) {
        lock.lock()
        guard blockedUntil.removeValue(forKey: name) != nil else {
            lock.unlock()
            return
        }
        let snapshot = blockedUntil
        lock.unlock()
        UserDefaults.standard.set(snapshot, forKey: defaultsKey)
    }


    func snapshot() -> [String: TimeInterval] {
        lock.lock()
        defer { lock.unlock() }
        return blockedUntil
    }
}





enum PrefetchRules {


    static let windowSec: ClosedRange<Double> = 20...30


    static let retryDelaySeconds: Double = 5


    static let maxResolveAttempts = 2


    static func remainingSeconds(duration: Double, elapsed: Double) -> Double? {
        guard elapsed.isFinite, elapsed >= 0 else { return nil }

        if duration.isFinite, duration > 0 {
            return max(0, duration - elapsed)
        }
        return elapsed
    }

    static func shouldPrefetch(remainingSec: Double?,
                               hasItem: Bool,
                               isResolving: Bool,
                               mode: PlayMode) -> Bool {

        guard mode == .listLoop || mode == .shuffle else { return false }
        guard hasItem, !isResolving else { return false }
        guard let remainingSec, remainingSec.isFinite else { return false }
        return windowSec.contains(remainingSec)
    }
}











enum CarRouteKind: String, Sendable {


    case carAudio


    case bluetooth


    case usb


    case other
}

enum CarAudioRules {


    static func shouldAutoplay(enabled: Bool, isPlaying: Bool, kind: CarRouteKind) -> Bool {
        guard enabled, !isPlaying else { return false }
        return kind == .carAudio || kind == .bluetooth
    }



    static func looksLikeCarName(_ name: String) -> Bool {
        let n = name.lowercased()
        let keys = ["car", "auto", "车", "byd", "tesla", "bmw", "benz", "audi", "volvo",
                    "toyota", "honda", "nissan", "mazda", "vw", "ford", "chevrolet", "buick",
                    "hyundai", "kia", "lexus", "porsche", "geely", "chery", "haval", "nio",
                    "xpeng", "li auto", "lynk", "mg ", "roewe", "wuling", "hop"]
        return keys.contains { n.contains($0) }
    }
}






enum PlaybackRestoreRules {


    static let minResumePositionSec: Double = 3


    static let minRemainingSec: Double = 8

    static func shouldResume(positionSec: Double, durationSec: Double) -> Bool {
        guard positionSec.isFinite, durationSec.isFinite, durationSec > 0 else { return false }
        let position = max(0, positionSec)
        guard position >= minResumePositionSec else { return false }
        return durationSec - position >= minRemainingSec
    }
}










struct ShuffleHistory: Equatable {


    private(set) var back: [Int] = []

    private(set) var forward: [Int] = []


    static let limit = 200

    var canGoBack: Bool { !back.isEmpty }


    mutating func recordAdvance(from current: Int) {
        guard current >= 0 else { return }
        if back.last != current { back.append(current) }
        if back.count > Self.limit { back.removeFirst(back.count - Self.limit) }
        forward.removeAll()
    }


    mutating func stepBack(from current: Int) -> Int? {
        guard let prev = back.popLast() else { return nil }
        if current >= 0 { forward.append(current) }
        return prev
    }


    mutating func stepForward(from current: Int) -> Int? {
        guard let next = forward.popLast() else { return nil }
        if current >= 0 { back.append(current) }
        return next
    }

    mutating func reset() {
        back.removeAll()
        forward.removeAll()
    }
}













enum ShuffleStart {







    static func index(ids: [String], currentID: String?, randomIn: (Range<Int>) -> Int) -> Int? {
        guard !ids.isEmpty else { return nil }
        let candidates = ids.indices.filter { currentID == nil || ids[$0] != currentID }

        guard !candidates.isEmpty else { return 0 }
        let pick = randomIn(0..<candidates.count)
        return candidates[min(max(pick, 0), candidates.count - 1)]
    }
}








enum SeekVerify {


    static let toleranceSec: Double = 0.4


    static let maxRetry: Int = 2

    static func shouldRetry(off: Double, attempt: Int) -> Bool {
        guard off.isFinite, off >= 0, attempt < maxRetry else { return false }
        return off > toleranceSec
    }
}








enum TrackEndRules {


    static let toleranceSec: Double = 0.05

    static func isReached(currentTime: Double, duration: Double) -> Bool {
        guard duration.isFinite, duration > 1, currentTime.isFinite else { return false }
        return currentTime >= duration - toleranceSec
    }
}








enum SeekTargetRules {

    static func target(fraction: Double, duration: Double) -> Double {
        guard duration.isFinite, duration > 0 else { return 0 }
        let f = fraction.isFinite ? fraction : 0
        return duration * min(max(f, 0), 1)
    }
}












enum PlaybackAdmissionRules {

    enum Admission: Equatable {

        case ok(verified: Bool)

        case reject(String)
    }


    static let clipHeaderSec: Double = 60

    static let clipMaxBytes: Int64 = 1_200_000





    static func admit(_ src: StreamSource, headerSec: Double?, declaredSec: Int,
                      allowLossless: Bool = false) -> Admission {

        guard PlaybackQualityRules.isUsable(src, songDurationSec: declaredSec,
                                            allowLossless: allowLossless) else {
            if StreamEncryptionRules.isEncrypted(src.url) { return .reject("加密包（.mgg/O8M）") }
            if PlaybackQualityRules.isPlaceholder(src, songDurationSec: declaredSec) {
                return .reject("占位提示音 / 试听片段（\(src.totalBytes) B）")
            }
            return .reject("档位不可播（\(src.format) \(src.kbps)kbps）")
        }

        if let h = headerSec, h.isFinite, h > 1,
           h < clipHeaderSec, src.totalBytes > 0, src.totalBytes <= clipMaxBytes,
           declaredSec >= 120 {
            return .reject("只有 \(Int(h))s 的片段（平台说 \(declaredSec)s）")
        }

        switch PlaybackCacheRules.gate(candidate: headerSec, expected: Double(declaredSec)) {
        case .match:
            return .ok(verified: true)
        case .mismatch(let diff):
            return .reject("时长差 \(Int(diff))s（不是同一份文件）")
        case .unverified:
            return .ok(verified: false)
        }
    }
}












enum PlaybackTraceRules {


    static let starvationSec: TimeInterval = 0.2

    static let backwardJumpSec: Double = 1.0

    static let slowAdvanceSec: TimeInterval = 1.5

    static let stuckAdvanceSec: TimeInterval = 10.0


    static func isStarvation(lasted: TimeInterval) -> Bool {
        lasted.isFinite && lasted >= starvationSec
    }





    static func isBackwardJump(from previous: Double, to current: Double,
                               isPlaying: Bool) -> Bool {
        guard isPlaying, previous.isFinite, current.isFinite else { return false }
        return current < previous - backwardJumpSec
    }


    enum Advance: String {
        case normal = "正常"
        case slow = "慢"
        case stuck = "卡住"
    }

    static func advanceKind(gap: TimeInterval) -> Advance {
        if !gap.isFinite || gap >= stuckAdvanceSec { return .stuck }
        if gap > slowAdvanceSec { return .slow }
        return .normal
    }
}



















enum QueueScope {

    static func pair(_ list: [Song], tapped: Song) -> (songs: [Song], index: Int)? {
        guard let index = list.firstIndex(where: { $0.id == tapped.id }) else { return nil }
        return (list, index)
    }
}
