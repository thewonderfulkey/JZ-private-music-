import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌手大全 3 列头像墙卡片：88 圆头像 + 名字 1 行 + 副标题（目录=粉丝；搜索=别名/曲数/歌手）；点卡进歌手页。
struct ArtistDirectoryCard: View {
    let artist: ArtistSummary
    /// nil = 歌手目录（显示真实粉丝数）；搜索态传别名/曲数（搜索档案接口不返回粉丝，不能显示假 0 粉丝）。
    let subtitle: String?

    init(artist: ArtistSummary, subtitle: String? = nil) {
        self.artist = artist
        self.subtitle = subtitle
    }

    private var subtitleText: String {
        if let subtitle, !subtitle.isEmpty { return subtitle }
        return DiscoverCopy.shortCount(artist.fans) + "粉丝"
    }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            avatar
            Text(artist.name)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            Text(subtitleText)
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(Palette.surface)
            RemoteImage(urlString: artist.avatarURL, contentMode: .fill)
        }
        .frame(width: DiscoverListMetrics.artistAvatarSide,
               height: DiscoverListMetrics.artistAvatarSide)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    /// 卡片朗读/用例定位：以歌手名开头（目录="名字 N粉丝"；搜索="名字 副标题"）。
    static func accessibilityLabel(for artist: ArtistSummary, subtitle: String? = nil) -> String {
        if let subtitle, !subtitle.isEmpty { return "\(artist.name) \(subtitle)" }
        return "\(artist.name) \(DiscoverCopy.shortCount(artist.fans))粉丝"
    }
}
