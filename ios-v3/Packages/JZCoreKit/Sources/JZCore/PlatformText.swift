import Foundation

/// 平台短名唯一源（FR-UI 旧版对齐）：列表胶囊、搜索状态行、队列等紧凑位置只读这里。
///
/// 旧版 `PlatformChip`/`Song.shortName` 的短名口径：QQ / 网易 / 酷我 / 酷狗 / 本地；
/// B 站榜行的 `DisplayedTrack.platform` 复用 `.local`（FR-HOME-009），展示身份必须写「B站」。
/// `ShareText.displayName` 仍只负责分享/事实胶囊/错误文案的全名，不要拿它当列表短名。
public enum PlatformText {
    /// B 站榜行的展示来源短名唯一源；`DiscoverCopy.biliSourceShort` 仅为兼容别名，新代码统一读这里。
    public static let bilibili = "B站"

    public static func shortName(_ platform: MusicPlatform) -> String {
        switch platform {
        case .qq: return "QQ"
        case .netease: return "网易"
        case .kuwo: return "酷我"
        case .kugou: return "酷狗"
        case .local: return "本地"
        }
    }

    /// 展示身份：B 站榜单行写「B站」，其余按平台短名。
    public static func shortName(for track: DisplayedTrack) -> String {
        track.isBilibiliChartRow ? bilibili : shortName(track.platform)
    }
}
