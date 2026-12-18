import Foundation

// MARK: - 30 秒线性淡出（FR-SLEEP-004）

/// 定时到点后的全局淡出曲线。纯函数：不读时钟、不做 I/O；时间由调用方传入。
/// 旧版每 0.1s 走 1/300 步（共 30s），这里用连续时间等价：`master = 1 - elapsed / duration`。
public enum FadePlanner {
    /// 主音量（0…1）：`elapsed <= 0` → 1；`elapsed >= duration` → 0；中间线性下降。
    /// 默认时长 = `SleepPolicies.fadeOutSeconds`（30s）。非有限输入不会产出 NaN/Inf。
    public static func master(elapsed: TimeInterval,
                              duration: TimeInterval = SleepPolicies.fadeOutSeconds) -> Float {
        let progress = normalizedProgress(elapsed: elapsed, duration: duration)
        return Float(1 - progress)
    }

    /// 淡出剩余秒数：`clamp(duration - elapsed, 0...duration)`；`duration <= 0` 或已走完 → 0。
    public static func remainingSeconds(elapsed: TimeInterval,
                                        duration: TimeInterval = SleepPolicies.fadeOutSeconds) -> TimeInterval {
        guard duration.isFinite, duration > 0 else { return 0 }
        let clamped: TimeInterval
        if elapsed.isFinite {
            clamped = min(max(elapsed, 0), duration)
        } else {
            clamped = elapsed > 0 ? duration : 0
        }
        return duration - clamped
    }

    private static func normalizedProgress(elapsed: TimeInterval, duration: TimeInterval) -> Double {
        guard duration.isFinite, duration > 0 else { return 1 }
        guard elapsed.isFinite else { return elapsed > 0 ? 1 : 0 }
        guard elapsed > 0 else { return 0 }
        guard elapsed < duration else { return 1 }
        return elapsed / duration
    }
}

// MARK: - 混音 / 等响度 / 层包络（FR-SLEEP-002）

/// 多层混音纯规则：默认音量、clamp、等响度 `trim = 1/√n`、生效音量、层包络。
/// 引擎把 `effectiveVolume` 的结果直接下发给混音端口（端口只接受最终音量）。
public enum SleepMixRule {
    /// 单层默认音量（= `SleepPolicies.defaultLayerVolume`，0.70）。
    public static let defaultLevel: Float = SleepPolicies.defaultLayerVolume

    /// 单层音量 clamp 到 `SleepPolicies.layerVolumeRange`（0…1）；NaN/±Inf 也收敛到端点。
    public static func clampLevel(_ value: Float) -> Float {
        let range = SleepPolicies.layerVolumeRange
        guard value.isFinite else {
            return value > range.upperBound ? range.upperBound : range.lowerBound
        }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    /// 等响度系数：`1 / sqrt(max(1, activeCount))`（1 层→1、4 层→0.5、9 层→1/3）。
    public static func trim(activeCount: Int) -> Float {
        let count = Float(max(1, activeCount))
        return 1 / count.squareRoot()
    }

    /// 生效音量（旧版公式）：`clamp(envelope * level * master * trim, 0, 1)`。
    public static func effectiveVolume(level: Float, envelope: Float, master: Float,
                                       activeCount: Int) -> Float {
        clampLevel(envelope * level * master * trim(activeCount: activeCount))
    }

    /// 层包络推进：向目标（开→1、关→0）走 `|step|`，结果 clamp 到 0…1。
    /// 默认节拍 `SleepPolicies.tickSeconds`、步进 `SleepPolicies.layerFadeStep`（约 0.5s 走完）。
    public static func advanceEnvelope(_ current: Float, isOn: Bool, step: Float) -> Float {
        let delta = abs(step)
        let next = isOn ? current + delta : current - delta
        return clampLevel(next)
    }
}

// MARK: - 定时（FR-SLEEP-004）

/// 定时纯规则：自定义范围 clamp（1…720 分钟）与倒计时剩余整秒。
public enum SleepTimerRules {
    /// 把任意分钟数 clamp 到 `SleepPolicies.customTimerRange`（1…720）。
    public static func clampMinutes(_ minutes: Int) -> Int {
        let range = SleepPolicies.customTimerRange
        return min(max(minutes, range.lowerBound), range.upperBound)
    }

    /// 倒计时剩余整秒：无定时（`nil`）或已到点 → 0；否则向上取整
    /// （刚设 1 分钟定时剩余 59.2s 仍显示 1:00，到点前一瞬显示 0:01）。
    public static func remainingSeconds(endsAt: Date?, now: Date) -> Int {
        guard let endsAt else { return 0 }
        let interval = endsAt.timeIntervalSince(now)
        guard interval > 0 else { return 0 }
        return Int(interval.rounded(.up))
    }
}

// MARK: - 资产：文件名 / 占用 / LRU 淘汰 / 取流校验（FR-SLEEP-005/008）

/// 助眠资产纯规则（无 I/O；尺寸与扩展名复用 `SleepPolicies`/`StreamPolicies`/`StreamVerifier`，不另写表）。
public enum SleepAssetRules {
    /// 文件事实（`SleepAssetFile` 在 JZDomain；调用方映射为 `FileFacts` 传入）。
    public struct FileFacts: Equatable, Sendable {
        public let name: String
        public let bytes: Int64
        public let modifiedAt: Date

        public init(name: String, bytes: Int64, modifiedAt: Date) {
            self.name = name
            self.bytes = bytes
            self.modifiedAt = modifiedAt
        }
    }

    /// 占用统计：`count` 个可播文件、合计 `bytes` 字节。
    public struct Usage: Equatable, Sendable {
        public let count: Int
        public let bytes: Int64

        public init(count: Int, bytes: Int64) {
            self.count = count
            self.bytes = bytes
        }
    }

    // MARK: 文件名

    /// 落盘文件名：`<id>.<ext>`；扩展名来自目录（`fileExtension`），去前导点/空白并小写。
    public static func fileName(id: String, fileExtension: String) -> String {
        let cleaned = fileExtension
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
            .lowercased()
        return cleaned.isEmpty ? id : "\(id).\(cleaned)"
    }

    /// 文件名是否以可播扩展名结尾（大小写不敏感；集合 = `SleepPolicies.playableExtensions`）。
    public static func isPlayableFile(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return SleepPolicies.playableExtensions.contains(ext)
    }

    // MARK: 占用与淘汰

    /// 占用统计：只计可播扩展名文件（非音频/临时文件不计入 count 与 bytes）。
    public static func usage(files: [FileFacts]) -> Usage {
        var count = 0
        var bytes: Int64 = 0
        for file in files where isPlayableFile(file.name) {
            count += 1
            bytes += max(0, file.bytes)
        }
        return Usage(count: count, bytes: bytes)
    }

    /// LRU 淘汰计划：只对可播文件计总量；按 `modifiedAt` 升序（同刻按 `name` 升序）删到总量 ≤ `limit`，
    /// 返回待删文件名（删除顺序）。非可播文件不计入、也不在计划内；只接收 cache 目录文件，
    /// downloads 永不自动淘汰由调用方保证。默认上限 = `SleepPolicies.cacheMaxBytes`（200MB）。
    public static func evictionPlan(files: [FileFacts],
                                    limit: Int64 = SleepPolicies.cacheMaxBytes) -> [String] {
        let playable = files.filter { isPlayableFile($0.name) }
        var total = playable.reduce(Int64(0)) { $0 + max(0, $1.bytes) }
        guard total > limit else { return [] }
        let ordered = playable.sorted { lhs, rhs in
            if lhs.modifiedAt != rhs.modifiedAt { return lhs.modifiedAt < rhs.modifiedAt }
            return lhs.name < rhs.name
        }
        var removed: [String] = []
        for file in ordered {
            guard total > limit else { break }
            removed.append(file.name)
            total -= max(0, file.bytes)
        }
        return removed
    }

    // MARK: 取流校验

    /// 校验一次取流/下载响应；`nil` = 接受，否则返回映射后的 `AppFailure`（技术细节只进诊断）。
    /// 顺序：非 2xx → `.httpStatus`；空 body → `.decodeFailed`；超 `maxBytes` → `.unknown("sleep-asset-too-large")`；
    /// HTML/XML → `.fakeHTTP200`；加密包 → `.encryptedRejected`；
    /// 可播容器（嗅探优先，mp3/wav 等）或 `audio/*` / `octet-stream` / `mpeg` 声明 → 接受；其余 → `.decodeFailed`。
    public static func validate(status: Int, headers: [String: String], body: Data,
                                maxBytes: Int64 = SleepPolicies.maxAssetBytes) -> AppFailure? {
        guard (200..<300).contains(status) else { return .httpStatus(status) }
        guard !body.isEmpty else { return .decodeFailed }
        guard Int64(body.count) <= maxBytes else { return .unknown("sleep-asset-too-large") }
        let head = [UInt8](body.prefix(StreamPolicies.sniffHeadBytes))
        if StreamVerifier.looksLikeMarkup(head: head) { return .fakeHTTP200 }
        if StreamVerifier.isEncryptedPackage(url: URL(fileURLWithPath: ""), head: head) {
            return .encryptedRejected
        }
        let sniffed = StreamVerifier.sniffContainer(head: head)
        if StreamPolicies.playableContainers.contains(sniffed) { return nil }
        guard declaresAudio(contentType: contentType(in: headers)) else { return .decodeFailed }
        return nil
    }

    private static func contentType(in headers: [String: String]) -> String {
        for (key, value) in headers where key.lowercased() == "content-type" {
            return value.lowercased()
        }
        return ""
    }

    private static func declaresAudio(contentType: String) -> Bool {
        let mediaType = contentType.trimmingCharacters(in: .whitespacesAndNewlines)
        return mediaType.hasPrefix("audio/")
            || mediaType.contains("octet-stream")
            || mediaType.contains("mpeg")
    }
}
