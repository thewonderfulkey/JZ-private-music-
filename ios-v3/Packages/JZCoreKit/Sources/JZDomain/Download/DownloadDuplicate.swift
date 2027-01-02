import Foundation
import JZCore

/// T130：下载重复确认（旧版约定）的唯一口径 —— 库中「已完成且文件在」的同一录音条目、
/// 已存在词条的展示投影、用户三选一的动作路由。判定只委托唯一 `IdentityEngine`；
/// 界面与模型只读这里的结果，不另写一套相似度/包含/歌名特判。

/// 用户在「已存在」提示里的三个动作。
public enum DownloadDuplicateChoice: Equatable, Sendable {
    /// 仍然下载（两份并存）。
    case keepBoth
    /// 覆盖本地（删旧再下）。
    case replace
    /// 取消：什么都不做，收起提示。
    case cancel
}

/// 一次确认后要做的事（纯值；取消 = nil）。
public struct DownloadDuplicatePlan: Equatable, Sendable {
    public let track: DisplayedTrack
    public let quality: QualityTier
    /// 覆盖时要删的已存在条目 id（只含提示里判为同一录音的那些）；并存为空。
    public let deleteIDs: [DownloadID]

    public init(track: DisplayedTrack, quality: QualityTier, deleteIDs: [DownloadID]) {
        self.track = track
        self.quality = quality
        self.deleteIDs = deleteIDs
    }
}

/// 已存在词条的展示投影：有什么显示什么，取不到的项为 nil（界面不显示，不编造）。
public struct DownloadDuplicateDetails: Equatable, Sendable {
    public let title: String
    public let artistLine: String
    public let album: String?
    public let duration: String?
    public let quality: String?
    public let size: String?
    public let coverURL: String?
    public let coverFallbackURL: String?

    public init(title: String, artistLine: String, album: String?, duration: String?,
                quality: String?, size: String?, coverURL: String?,
                coverFallbackURL: String?) {
        self.title = title
        self.artistLine = artistLine
        self.album = album
        self.duration = duration
        self.quality = quality
        self.size = size
        self.coverURL = coverURL
        self.coverFallbackURL = coverFallbackURL
    }
}

/// 下载前的「已存在」提示：请求目标 + 库里命中的已完成条目（主条目 = 最近完成的一份）。
public struct DownloadDuplicatePrompt: Equatable, Sendable {
    public let requested: DisplayedTrack
    public let quality: QualityTier
    public let existing: DownloadItem
    public let matches: [DownloadItem]
    public let details: DownloadDuplicateDetails

    public init(requested: DisplayedTrack, quality: QualityTier, existing: DownloadItem,
                matches: [DownloadItem], details: DownloadDuplicateDetails) {
        self.requested = requested
        self.quality = quality
        self.existing = existing
        self.matches = matches
        self.details = details
    }

    /// 命中份数（>1 时界面说明覆盖会一起删）。
    public var matchCount: Int { matches.count }
    /// 命中条目 id（覆盖时只删这些）。
    public var matchIDs: [DownloadID] { matches.map(\.id) }
}

public extension DownloadDuplicatePrompt {
    /// 三选一 → 动作路由（纯函数）：取消不触库；并存强建新份；覆盖删提示里列出的同录音条目再下。
    func plan(for choice: DownloadDuplicateChoice) -> DownloadDuplicatePlan? {
        switch choice {
        case .cancel:
            return nil
        case .keepBoth:
            return DownloadDuplicatePlan(track: requested, quality: quality, deleteIDs: [])
        case .replace:
            return DownloadDuplicatePlan(track: requested, quality: quality, deleteIDs: matchIDs)
        }
    }
}

public enum DownloadDuplicateRules {
    /// 库中「已完成且文件在」的同一录音条目：同一 TrackID 也算已有；同录音只委托
    /// `IdentityEngine.sameRecordingExactTitle`（T124 口径：括号歌名、歌手别名/转写视为同一首；
    /// 不同版本、不同歌手不算）。按完成时间从新到旧排序，最近完成的排第一。
    public static func matches(items: [DownloadItem], track: DisplayedTrack) -> [DownloadItem] {
        let ref = track.recordingRef
        return items
            .filter { item in
                guard item.status == .completed, !item.fileMissing else { return false }
                if item.track.id == track.id { return true }
                return IdentityEngine.sameRecordingExactTitle(item.track.recordingRef, ref)
            }
            .sorted { lhs, rhs in
                let left = lhs.finishedAt ?? lhs.createdAt
                let right = rhs.finishedAt ?? rhs.createdAt
                if left != right { return left > right }
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
                return lhs.id.rawValue.uuidString > rhs.id.rawValue.uuidString
            }
    }

    /// 是否展示「已存在」提示以及展示哪一条（没有已完成且文件在的同录音条目 → nil）。
    public static func prompt(items: [DownloadItem], track: DisplayedTrack,
                              quality: QualityTier) -> DownloadDuplicatePrompt? {
        let hits = matches(items: items, track: track)
        guard let primary = hits.first else { return nil }
        return DownloadDuplicatePrompt(requested: track, quality: quality, existing: primary,
                                       matches: hits, details: details(for: primary))
    }

    /// 已存在词条的展示字段（缺的项为 nil）。
    public static func details(for item: DownloadItem) -> DownloadDuplicateDetails {
        let album = item.track.album.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawCover = item.track.coverURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        let coverURL = (rawCover?.isEmpty ?? true) ? nil : rawCover
        let fallback = coverURL == nil ? item.fileName.map {
            LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: $0)
        } : nil
        return DownloadDuplicateDetails(
            title: item.track.title,
            artistLine: item.track.artistLine,
            album: album.isEmpty ? nil : album,
            duration: durationText(fileDuration(item)),
            quality: qualityText(for: item),
            size: item.progress.receivedBytes > 0
                ? ByteText.text(item.progress.receivedBytes) : nil,
            coverURL: coverURL,
            coverFallbackURL: fallback)
    }

    private static func fileDuration(_ item: DownloadItem) -> TimeInterval? {
        if let duration = item.fileFacts?.duration, duration > 0 { return duration }
        return item.track.duration > 0 ? item.track.duration : nil
    }

    private static func durationText(_ seconds: TimeInterval?) -> String? {
        guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
        let total = Int(seconds.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secondPart = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secondPart) }
        return String(format: "%d:%02d", minutes, secondPart)
    }

    private static func qualityText(for item: DownloadItem) -> String? {
        let container = item.container ?? item.fileFacts?.container
        if item.origin == .localFile {
            guard let container, container != .unknown else { return "本地" }
            return "本地 · \(container.fileExtension.uppercased())"
        }
        let tier = (item.actualQuality ?? item.requestedQuality).displayName
        guard let container, container != .unknown else { return tier }
        return "\(tier) · \(container.fileExtension.uppercased())"
    }
}
