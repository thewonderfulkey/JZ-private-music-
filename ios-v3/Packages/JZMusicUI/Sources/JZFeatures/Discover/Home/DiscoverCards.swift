import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 主屏卡片尺寸与骨架尺寸（Home 唯一来源；卡片/骨架共用同一组常量）。
enum DiscoverHomeMetrics {
    static let artistSide: CGFloat = 64
    static let artistCardWidth: CGFloat = 80
    static let recentCardSide: CGFloat = 104
    static let squareCardSide: CGFloat = 132
    static let newCardWidth: CGFloat = 300
    static let newCardHeight: CGFloat = 100
    static let newCoverSide: CGFloat = 100
    static let newPanelWidth: CGFloat = newCardWidth - newCoverSide
    static let chartCoverSide: CGFloat = 44
    static let chartRowHeight: CGFloat = 56
    static let chartRankWidth: CGFloat = 28
    /// Banner 卡高（旧版基线 148；148–150 区间）。
    static let bannerHeight: CGFloat = 148
    /// Banner 页码点：当前页宽/圆点宽/高（仅视觉，不参与业务阈值）。
    static let bannerDotCurrentWidth: CGFloat = 14
    static let bannerDotWidth: CGFloat = 5
    static let bannerDotHeight: CGFloat = 5
    static let bannerDotSpacing: CGFloat = 5
    static let skeletonTitleWidth: CGFloat = 120
    static let skeletonTitleHeight: CGFloat = 18
    static let skeletonLineHeight: CGFloat = 12
    static let skeletonCardLineWidth: CGFloat = 96
    static let skeletonCardShortLineWidth: CGFloat = 64
    static let skeletonRowTitleWidth: CGFloat = 180
    static let skeletonRowMetaWidth: CGFloat = 110
    static let skeletonRowHeight: CGFloat = 44
    static let skeletonGenericHeight: CGFloat = 96
}

/// 模块标题行：标题 + 来源/数量 meta + 右侧「查看全部」（44pt 命中区，标识符由调用方给定）。
@MainActor
struct DiscoverHomeHeader<Destination: View>: View {
    let title: String
    let meta: String
    let viewAllIdentifier: String
    private let destination: () -> Destination

    init(title: String, meta: String, viewAllIdentifier: String,
         @ViewBuilder destination: @escaping () -> Destination) {
        self.title = title
        self.meta = meta
        self.viewAllIdentifier = viewAllIdentifier
        self.destination = destination
    }

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(Typography.sectionTitle)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                Text(meta)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.s)
            NavigationLink {
                destination()
            } label: {
                Text(DiscoverCopy.viewAll)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(viewAllIdentifier)
        }
        .padding(.horizontal, Spacing.l)
    }
}

/// 歌手大全横滑头像卡：圆头像 + 名字 + 粉丝数（真实粉丝数，不造假）。
@MainActor
struct DiscoverHomeArtistCard: View {
    let artist: ArtistSummary

    var body: some View {
        VStack(spacing: Spacing.xs) {
            RemoteImage(urlString: artist.avatarURL, contentMode: .fill)
                .frame(width: DiscoverHomeMetrics.artistSide,
                       height: DiscoverHomeMetrics.artistSide)
                .clipShape(Circle())
                .overlay {
                    Circle().strokeBorder(Palette.secondaryText.opacity(0.25), lineWidth: 1)
                }
            Text(artist.name)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(DiscoverCopy.shortCount(artist.fans))
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
        .frame(width: DiscoverHomeMetrics.artistCardWidth)
        .contentShape(Rectangle())
    }
}

/// 最近播放横滑卡：封面（无图由 RemoteImage 给占位）+ 歌名 + 歌手。
@MainActor
struct DiscoverHomeRecentCard: View {
    let track: DisplayedTrack

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            RemoteImage(urlString: track.coverURL, contentMode: .fill)
                .frame(width: DiscoverHomeMetrics.recentCardSide,
                       height: DiscoverHomeMetrics.recentCardSide)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            Text(track.title)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
            Text(track.artistLine)
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
        .frame(width: DiscoverHomeMetrics.recentCardSide, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 最新单曲横滑宽卡（旧版基线 300×100）：左封面 + 右面板（新单曲角标 / 歌名 / 歌手 / 专辑）。
@MainActor
struct DiscoverHomeNewReleaseCard: View {
    let release: DiscoverRelease

    var body: some View {
        HStack(spacing: 0) {
            RemoteImage(urlString: release.track.coverURL, contentMode: .fill)
                .frame(width: DiscoverHomeMetrics.newCoverSide,
                       height: DiscoverHomeMetrics.newCardHeight)
                .clipped()
            VStack(alignment: .leading, spacing: 2) {
                Text(DiscoverCopy.newBadge)
                    .font(Typography.badge)
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Spacing.xs)
                    .padding(.vertical, 2)
                    .background(Palette.accentFill)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Spacer(minLength: Spacing.xs)
                Text(release.track.title)
                    .font(Typography.body)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                Text(release.track.artistLine)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                if release.track.album != "" {
                    Text(release.track.album)
                        .font(Typography.micro)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .frame(width: DiscoverHomeMetrics.newPanelWidth,
                   height: DiscoverHomeMetrics.newCardHeight,
                   alignment: .leading)
            .background(Palette.surface)
        }
        .frame(width: DiscoverHomeMetrics.newCardWidth, height: DiscoverHomeMetrics.newCardHeight)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card))
    }
}

/// 酷我热歌榜 / 网易热歌榜 / B 站榜模块行：官方 rank（原序，不重排）+ 封面（有图才显示）+ 歌名 + 歌手；
/// `trailingText` 可选（B 站模块传热度 `215.6万热`；酷我/网易不传，行为与 S1 逐字一致）。
@MainActor
struct DiscoverHomeChartRow: View {
    let rank: Int
    let track: DisplayedTrack
    let trailingText: String?

    init(rank: Int, track: DisplayedTrack, trailingText: String? = nil) {
        self.rank = rank
        self.track = track
        self.trailingText = trailingText
    }

    var body: some View {
        HStack(spacing: Spacing.m) {
            Text(String(format: "%02d", rank))
                .font(Typography.caption)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(rank <= 3 ? Palette.accent : Palette.secondaryText)
                .frame(width: DiscoverHomeMetrics.chartRankWidth, alignment: .trailing)
            if let cover = track.coverURL, cover != "" {
                RemoteImage(urlString: cover, contentMode: .fill)
                    .frame(width: DiscoverHomeMetrics.chartCoverSide,
                           height: DiscoverHomeMetrics.chartCoverSide)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(track.title)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                Text(track.artistLine)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let trailingText {
                Text(trailingText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: DiscoverHomeMetrics.chartRowHeight,
               alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 歌单广场横滑封面卡：132 封面 + 播放量角标 + 名称 2 行（不写创建者，信息让给封面）。
@MainActor
struct DiscoverHomeSquareCard: View {
    let summary: PlaylistSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            RemoteImage(urlString: summary.coverURL, contentMode: .fill)
                .frame(width: DiscoverHomeMetrics.squareCardSide,
                       height: DiscoverHomeMetrics.squareCardSide)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                .overlay(alignment: .bottomLeading) {
                    DiscoverHomePlayCountBadge(count: summary.playCount)
                }
            Text(summary.name)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: DiscoverHomeMetrics.squareCardSide, alignment: .leading)
        }
        .frame(width: DiscoverHomeMetrics.squareCardSide, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 歌单封面左下角的播放量角标（数量用 `DiscoverCopy.shortCount`，不另写一套缩写）。
@MainActor
struct DiscoverHomePlayCountBadge: View {
    let count: Int

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "headphones")
                .font(Typography.micro)
            Text(DiscoverCopy.shortCount(count))
                .font(Typography.badge)
                .monospacedDigit()
        }
        .foregroundStyle(Palette.background)
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, 2)
        .background(Palette.primaryText.opacity(0.72))
        .clipShape(Capsule())
        .padding(Spacing.xs)
        .accessibilityHidden(true)
    }
}
