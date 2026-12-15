import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌单广场 3 列卡片：1:1 封面（左下播放量角标）+ 名称 2 行 + 首数；不写创建者（信息让给封面）。
struct PlaylistSquareCard: View {
    let item: PlaylistSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            cover
            Text(item.name)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(item.songCount) 首")
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cover: some View {
        ZStack(alignment: .bottomLeading) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.row)
                    .fill(Palette.surface)
                RemoteImage(urlString: item.coverURL, contentMode: .fill)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            playCountBadge
        }
    }

    private var playCountBadge: some View {
        Text("\(DiscoverCopy.shortCount(item.playCount)) 播放")
            .font(Typography.micro)
            .foregroundStyle(Palette.background)
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, Spacing.xs)
            .background(Palette.primaryText.opacity(DiscoverListMetrics.badgeOpacity))
            .clipShape(Capsule())
            .padding(Spacing.xs)
            .accessibilityHidden(true)
    }

    /// 卡片朗读/用例定位：以歌单名开头（"名称 首数 播放量"），如 "Demo 最新歌单 001 120 首 12345 播放"。
    static func accessibilityLabel(for item: PlaylistSummary) -> String {
        "\(item.name) \(item.songCount) 首 \(DiscoverCopy.shortCount(item.playCount)) 播放"
    }
}

/// 歌单广场 3 列 · 网易来源卡（S2）：1:1 封面 + 名称 2 行 + `N 首` / `网易歌单`。
/// 网易列表无播放量/创建者（哨兵 `playCount == 0`、`creator == ""`）→ **不显示播放量角标**，不伪造 0 播放。
struct NeteasePlaylistGridCard: View {
    let item: PlaylistSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            cover
            Text(item.name)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(DiscoverCopy.neteasePlaylistCardMeta(item.songCount))
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.row)
                .fill(Palette.surface)
            RemoteImage(urlString: item.coverURL, contentMode: .fill)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    /// 卡片朗读/用例定位：名称 + `N 首` / `网易歌单`（如 "Demo 网易歌单 001 55 首"；0 首不写假 0）。
    static func accessibilityLabel(for item: PlaylistSummary) -> String {
        "\(item.name) \(DiscoverCopy.neteasePlaylistCardMeta(item.songCount))"
    }
}
