import Foundation

/// 分享文案（FR-PLAY-016 / FR-SYS-008）：只含歌名/歌手/专辑/来源，**不含任何链接或签名**。
public enum ShareText {
    public static func make(_ track: DisplayedTrack) -> String {
        var parts = ["《\(track.title)》", track.artistLine]
        if !track.album.isEmpty {
            parts.append(track.album)
        }
        // B 站榜行展示身份来自榜单行（FR-HOME-009）：来源写「B站」，不写被复用的 `.local` 占位。
        let source = track.isBilibiliChartRow ? DiscoverCopy.biliSourceShort
            : displayName(track.platform)
        parts.append("来自\(source)")
        return parts.joined(separator: " · ")
    }

    public static func displayName(_ platform: MusicPlatform) -> String {
        switch platform {
        case .qq: return "QQ音乐"
        case .netease: return "网易云音乐"
        case .kuwo: return "酷我音乐"
        case .kugou: return "酷狗音乐"
        case .local: return "本地文件"
        }
    }
}
