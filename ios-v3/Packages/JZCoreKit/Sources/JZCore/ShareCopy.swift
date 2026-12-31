import Foundation

/// 分享（T106）用户可见文案唯一表。视图只引用这里，不写错误/空态文案（G15）。
public enum ShareCopy {
    // MARK: - 面板 / 模式

    public static let panelTitle = "分享"
    public static let close = "关闭"
    public static let modeCard = "卡片"
    public static let modeSong = "歌曲"
    public static let cardSend = "分享卡片"
    public static let cardHint = "以封面为主视觉，生成一张纸色卡片"
    public static let cardGenerating = "正在生成卡片…"
    public static let cardRenderFailed = "卡片没生成出来，再试一次"
    public static let songChooseQuality = FailureCopy.downloadChooseQuality
    public static let shareSending = "正在打开系统分享…"
    public static let shareDone = "已分享"
    public static let shareCancelled = "已取消"
    public static let embedding = "正在把封面和歌曲信息写进文件…"
    /// 卡片底部的 JZ 音乐标识。
    public static let jzMark = "JZ 音乐"

    // MARK: - 音质 / 已下载

    /// 三档短标签（128K / 320K / FLAC）；名称与说明沿用 `QualityTier.displayName` / `FailureCopy.qualityHint`。
    public static func qualityBadge(_ tier: QualityTier) -> String {
        switch tier {
        case .standard: return "128K"
        case .high: return "320K"
        case .lossless: return "FLAC"
        }
    }

    /// 已下载档位标注（列表标明哪档可直接分享）。
    public static let downloadedDirect = "已下载，可直接分享"

    public static func downloadedBanner(_ tier: QualityTier) -> String {
        "\(tier.displayName) \(qualityBadge(tier)) · \(downloadedDirect)"
    }

    /// 已下载但音质不一致：不下载、不分享，回到音质选择并明确提示已下载档位。
    public static func qualityMismatch(downloaded: QualityTier) -> String {
        let badge = qualityBadge(downloaded)
        return "已下载的是 \(badge)，要直接分享请选 \(badge)"
    }

    // MARK: - 歌曲文件元数据内嵌失败提示

    public static let missingCoverForShare = "这首歌没有封面，分享不了带信息的歌曲文件"
    public static let embeddingUnsupported = "这个音质格式不能把封面写进文件，换一个音质再试"
    public static let songFileUnavailable = "歌曲文件没准备好，再试一次"

    // MARK: - 卡片内容

    public static let unknownAlbum = "未知专辑"
    public static let unknownTitle = "未知歌曲"

    public static func sourceLine(_ source: String) -> String {
        "来自\(source)"
    }
}

/// 分享卡片内容（纯数据；JZCore 不依赖 JZUI/JZDomain）。
/// 只含歌名/歌手/专辑/来源/JZ 标识：**不含链接、二维码、签名、接口地址**。
public struct ShareCardContent: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let source: String
    public let mark: String

    public init(title: String, artist: String, album: String,
                source: String, mark: String = ShareCopy.jzMark) {
        self.title = title
        self.artist = artist
        self.album = album
        self.source = source
        self.mark = mark
    }

    public init(track: DisplayedTrack) {
        let cleanedTitle = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(title: cleanedTitle.isEmpty ? ShareCopy.unknownTitle : cleanedTitle,
                  artist: track.artistLine,
                  album: track.album.trimmingCharacters(in: .whitespacesAndNewlines),
                  source: ShareText.sourceName(for: track))
    }

    /// 空专辑不留空段，显示设计好的占位。
    public var albumLine: String {
        album.isEmpty ? ShareCopy.unknownAlbum : album
    }

    public var sourceLine: String {
        ShareCopy.sourceLine(source)
    }
}
