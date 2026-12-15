import SwiftUI
import JZCore
import JZUI

/// 歌单详情固定 header 的头部：112 方头图 + 名称（`screen.playlist`）+ 创建者/首数/来源 + 播放量 + 已载入说明。
struct PlaylistDetailHero: View {
    let name: String
    let creator: String
    let coverURL: String?
    let totalSongCount: Int
    let playCount: Int
    let loadedNote: String?

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            cover
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(name)
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(2)
                    .accessibilityIdentifier("screen.playlist")
                Text(DiscoverCopy.playlistMeta(songCount: totalSongCount, creator: creator))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(2)
                Text(playCountText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("discover.playlist.playCount")
                if let loadedNote {
                    Text(loadedNote)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("discover.playlist.loaded")
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.row)
                .fill(Palette.surface)
            RemoteImage(urlString: coverURL, contentMode: .fill)
        }
        .frame(width: DiscoverListMetrics.playlistCoverSide,
               height: DiscoverListMetrics.playlistCoverSide)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .accessibilityHidden(true)
    }

    private var playCountText: String {
        "\(DiscoverCopy.shortCount(playCount)) 次播放"
    }
}
