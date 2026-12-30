import Foundation
import JZCore

/// T76 无损升级：把下载库里旧的有损文件换成“同一录音身份”的真无损。
/// 拿不到真无损或任何一步失败都保留原文件（绝不先删旧）；解析/身份/下载/验真/写回全部复用唯一引擎。
public enum LosslessUpgradeRules {
    /// 候选：已完成、文件在、容器已知且不是无损（flac/wav/ape 不动；unknown 不猜）。
    public static func isCandidate(_ item: DownloadItem) -> Bool {
        guard item.status == .completed, !item.fileMissing,
              item.localPath != nil, item.fileName != nil else { return false }
        guard let container = item.container ?? item.fileFacts?.container,
              container != .unknown else { return false }
        return !container.isLossless
    }

    /// 可用于替换的解析结果：必须是网络源（真下载，不搬本地/缓存）且达到无损档。
    public static func isUsableLossless(_ audio: ResolvedAudio) -> Bool {
        audio.origin == .network && QualityPicker.satisfies(audio, want: .lossless)
    }

    /// 属于“没有可用的无损源/身份不匹配”：保留原文件并继续下一首，不算环境失败。
    public static func keepsWithoutLossless(_ failure: AppFailure) -> Bool {
        switch failure {
        case .noSource, .identityRejected: return true
        default: return false
        }
    }

    /// 必须中止整批的失败（离线/蜂窝限制/超时/用户取消/风控 403·429）。
    public static func haltsBatch(_ failure: AppFailure) -> Bool {
        switch failure {
        case .offline, .cellularBlocked, .timeout, .cancelled: return true
        case .httpStatus(let code): return code == 403 || code == 429
        default: return false
        }
    }

    /// 落盘后的容器必须真的是无损（真值来自文件头嗅探，不信解析自报）。
    public static func verifiedContainer(head: [UInt8]) -> AudioContainer? {
        let container = StreamVerifier.sniffContainer(head: head)
        return container.isLossless ? container : nil
    }
}

/// 替换记录需要的最小事实（只由 `LosslessUpgradeEngine` 在验真后构造）。
public struct LosslessUpgradeReplacement: Equatable, Sendable {
    public let trackID: TrackID
    public let fileName: String
    public let localPath: String
    public let receivedBytes: Int64
    public let expectedBytes: Int64?
    public let container: AudioContainer
    public let backend: BackendID?

    public init(trackID: TrackID, fileName: String, localPath: String,
                receivedBytes: Int64, expectedBytes: Int64?,
                container: AudioContainer, backend: BackendID?) {
        self.trackID = trackID
        self.fileName = fileName
        self.localPath = localPath
        self.receivedBytes = receivedBytes
        self.expectedBytes = expectedBytes
        self.container = container
        self.backend = backend
    }
}

public struct LosslessUpgradeKept: Equatable, Sendable {
    public let trackID: TrackID
    public let title: String

    public init(trackID: TrackID, title: String) {
        self.trackID = trackID
        self.title = title
    }
}

public struct LosslessUpgradeFailure: Equatable, Sendable {
    public let trackID: TrackID
    public let title: String
    public let failure: AppFailure

    public init(trackID: TrackID, title: String, failure: AppFailure) {
        self.trackID = trackID
        self.title = title
        self.failure = failure
    }
}

public struct LosslessUpgradeProgress: Equatable, Sendable {
    public let finished: Int
    public let total: Int
    public let currentTitle: String
    public let stopped: Bool

    public init(finished: Int, total: Int, currentTitle: String, stopped: Bool = false) {
        self.finished = max(0, finished)
        self.total = max(0, total)
        self.currentTitle = currentTitle
        self.stopped = stopped
    }
}

public struct LosslessUpgradeReport: Equatable, Sendable {
    public var upgraded: [TrackID]
    public var keptNoLossless: [LosslessUpgradeKept]
    public var failed: [LosslessUpgradeFailure]
    public var stopped: Bool
    public var blocked: AppFailure?

    public init(upgraded: [TrackID] = [], keptNoLossless: [LosslessUpgradeKept] = [],
                failed: [LosslessUpgradeFailure] = [], stopped: Bool = false,
                blocked: AppFailure? = nil) {
        self.upgraded = upgraded
        self.keptNoLossless = keptNoLossless
        self.failed = failed
        self.stopped = stopped
        self.blocked = blocked
    }

    public var isSuccess: Bool {
        failed.isEmpty && !stopped && blocked == nil
    }

    public var summary: String {
        if let blocked {
            return "未开始：" + FailureCopy.message(for: blocked)
        }
        var parts = ["已升级 \(upgraded.count) 首",
                     "保留 \(keptNoLossless.count) 首"]
        if !failed.isEmpty { parts.append("未升级 \(failed.count) 首") }
        if stopped { parts.append("已停止") }
        return parts.joined(separator: " · ")
    }
}

/// DownloadEngine 侧的两个能力（列表 + 成功后的记录交换）；独立协议避免改动既有 `DownloadServing` 的所有假件。
public protocol LosslessUpgradeApplying: Sendable {
    func losslessUpgradeCandidates() async -> [DownloadItem]
    /// 新文件已验真后才调用：更新记录→持久化→广播→删旧。返回 false 时不删旧、调用方清理新文件。
    func applyLosslessUpgrade(_ replacement: LosslessUpgradeReplacement) async -> Bool
}

public protocol LosslessUpgradeServing: Sendable {
    func losslessUpgradeCandidates() async -> [DownloadItem]
    func losslessUpgrade(_ trackIDs: [TrackID]) async -> LosslessUpgradeReport
    func stopLosslessUpgrade() async
    func losslessUpgradeProgress() async -> AsyncStream<LosslessUpgradeProgress>
}
