import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌手大全 3 列头像墙卡片：88 圆头像 + 名字 1 行 + 粉丝（万/亿缩写）；点卡进歌手页。
struct ArtistDirectoryCard: View {
    let artist: ArtistSummary

    var body: some View {
        VStack(spacing: Spacing.xs) {
            avatar
            Text(artist.name)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            Text(DiscoverCopy.shortCount(artist.fans) + "粉丝")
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

    /// 卡片朗读/用例定位：以歌手名开头（"名字 N粉丝"），如 "Z Demo 歌手 1 12345粉丝"。
    static func accessibilityLabel(for artist: ArtistSummary) -> String {
        "\(artist.name) \(DiscoverCopy.shortCount(artist.fans))粉丝"
    }
}
