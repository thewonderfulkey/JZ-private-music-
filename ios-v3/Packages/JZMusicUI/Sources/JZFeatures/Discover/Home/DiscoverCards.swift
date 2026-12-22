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
    /// 首页榜单模块行（M8-6 T1 回旧版契约）：固定 46 封面槽（圆角 8，无图也占位）、槽 60、rank 26。
    static let chartCoverSide: CGFloat = CGFloat(RowLayoutPolicy.moduleArtworkSide)
    static let chartCoverRadius: CGFloat = CGFloat(RowLayoutPolicy.moduleArtworkRadius)
    static let chartRowHeight: CGFloat = CGFloat(RowLayoutPolicy.moduleRowHeight)
    static let chartRankWidth: CGFloat = CGFloat(RowLayoutPolicy.moduleRankWidth)
    /// 最新单曲标题前叠放头像（旧版 22pt / 圆角 11 / 叠放间距 −8）。
    static let newReleaseAvatarSide: CGFloat = 22
    static let newReleaseAvatarOverlap: CGFloat = -8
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
            .buttonStyle(.jzPress)
            .accessibilityIdentifier(viewAllIdentifier)
        }
        .padding(.horizontal, Spacing.l)
    }
}

/// 带叠放封面的模块标题行（M8-6 T1「最新单曲」）：3 个 22pt 圆头像叠放 + 标题 + 同行 meta + 查看全部。
/// 旧版 `DiscoverView.newSongsSection` 同款；`DiscoverHomeHeader` 保持原签名不变（T6 复用其它模块）。
@MainActor
struct DiscoverHomeAvatarHeader<Destination: View>: View {
    let title: String
    let meta: String
    let coverTracks: [DisplayedTrack]
    let viewAllIdentifier: String
    private let destination: () -> Destination

    init(title: String,
         meta: String,
         coverTracks: [DisplayedTrack],
         viewAllIdentifier: String,
         @ViewBuilder destination: @escaping () -> Destination) {
        self.title = title
        self.meta = meta
        self.coverTracks = coverTracks
        self.viewAllIdentifier = viewAllIdentifier
        self.destination = destination
    }

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.xs) {
            if coverTracks.count > 0 {
                HStack(spacing: DiscoverHomeMetrics.newReleaseAvatarOverlap) {
                    ForEach(Array(coverTracks.prefix(3).enumerated()), id: \.offset) { _, track in
                        TrackArtwork(track: track,
                                     side: DiscoverHomeMetrics.newReleaseAvatarSide,
                                     cornerRadius: DiscoverHomeMetrics.newReleaseAvatarSide / 2)
                            .overlay(Circle().strokeBorder(Palette.background, lineWidth: 1.5))
                    }
                }
                .accessibilityHidden(true)
            }
            Text(title)
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
            Text(meta)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
            Spacer(minLength: Spacing.xs)
            NavigationLink {
                destination()
            } label: {
                Text(DiscoverCopy.viewAll)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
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

/// 最近播放横滑卡：固定封面槽（`TrackArtwork`，无图占位/兜底）+ 歌名 + 歌手。
@MainActor
struct DiscoverHomeRecentCard: View {
    let track: DisplayedTrack

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            TrackArtwork(track: track,
                         side: DiscoverHomeMetrics.recentCardSide,
                         cornerRadius: Radius.row)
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

/// 最新单曲横滑宽卡（旧版基线 300×100）：左封面 + 右面板（模糊封面底 + 深色压暗 + 新单曲角标 +
/// 歌名 / 歌手 / 专辑 + 右下 play 三角）。深色可读优先：压暗 0.56（旧版 0.42），文字用白色层级。
@MainActor
struct DiscoverHomeNewReleaseCard: View {
    let release: DiscoverRelease

    var body: some View {
        HStack(spacing: 0) {
            TrackArtwork(track: release.track,
                         side: DiscoverHomeMetrics.newCoverSide,
                         cornerRadius: 0)
                .frame(width: DiscoverHomeMetrics.newCoverSide,
                       height: DiscoverHomeMetrics.newCardHeight)
                .clipped()
            panel
        }
        .frame(width: DiscoverHomeMetrics.newCardWidth, height: DiscoverHomeMetrics.newCardHeight)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card))
    }

    private var panel: some View {
        ZStack(alignment: .bottomTrailing) {
            background
            VStack(alignment: .leading, spacing: 2) {
                Text(DiscoverCopy.newBadge)
                    .font(Typography.badge)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, Spacing.xs)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.22)))
                Spacer(minLength: 2)
                Text(release.track.title)
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Text(release.track.artistLine)
                    .font(Typography.caption)
                    .foregroundStyle(Color.white.opacity(0.82))
                    .lineLimit(1)
                if release.track.album.count > 0 {
                    Text(release.track.album)
                        .font(Typography.micro)
                        .foregroundStyle(Color.white.opacity(0.70))
                        .lineLimit(1)
                }
            }
            .padding(.leading, Spacing.s)
            .padding(.trailing, Spacing.xxxl)
            .padding(.vertical, Spacing.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Image(systemName: "play.fill")
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.92))
                .padding(Spacing.s)
        }
        .frame(width: DiscoverHomeMetrics.newPanelWidth,
               height: DiscoverHomeMetrics.newCardHeight)
        .clipped()
    }

    /// 面板底：封面模糊放大 + 压暗；无图时 `TrackArtwork` 纸面占位被压暗成深灰，白字仍可读。
    private var background: some View {
        ZStack {
            TrackArtwork(track: release.track,
                         side: DiscoverHomeMetrics.newCardHeight,
                         cornerRadius: 0)
                .scaleEffect(2.0)
                .blur(radius: 16)
                .frame(width: DiscoverHomeMetrics.newPanelWidth,
                       height: DiscoverHomeMetrics.newCardHeight)
                .clipped()
            // 深色可读优先：0.56 压暗（旧版 0.42；亮封面上白字仍保持可读对比）。
            Color.black.opacity(0.56)
        }
    }
}

/// 酷我热歌榜 / 网易热歌榜 / B 站榜模块行（M8-6 T1 回旧版契约）：
/// 官方 rank 26 `%02d` 右对齐 + **固定 46 封面槽**（圆角 8，无图也占位；`TrackArtwork` 统一兜底）+
/// 歌名 17 medium + 副行 12（酷我/网易只歌手；B 站 `歌手 · 专辑`）+ 右侧 play 三角（B 站以热度替代）。
/// 旧版行槽 60；不再按 `coverURL` 有无隐藏封面/改变文字起点。
@MainActor
struct DiscoverHomeChartRow: View {
    let rank: Int
    let track: DisplayedTrack
    let trailingText: String?
    /// B 站模块副行保留旧版「歌手 · 专辑」；酷我/网易只显示歌手。
    let showsAlbum: Bool

    init(rank: Int,
         track: DisplayedTrack,
         trailingText: String? = nil,
         showsAlbum: Bool = false) {
        self.rank = rank
        self.track = track
        self.trailingText = trailingText
        self.showsAlbum = showsAlbum
    }

    var body: some View {
        HStack(spacing: Spacing.m) {
            Text(String(format: "%02d", rank))
                .font(Typography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(rank <= DiscoverListMetrics.topRankCount
                                 ? Palette.accent : Palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: DiscoverHomeMetrics.chartRankWidth, alignment: .trailing)
            TrackArtwork(track: track,
                         side: DiscoverHomeMetrics.chartCoverSide,
                         cornerRadius: DiscoverHomeMetrics.chartCoverRadius)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(track.title)
                    .font(Typography.body.weight(.medium))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.xs)
            if let trailingText {
                Text(trailingText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            } else {
                Image(systemName: "play.fill")
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.secondaryText.opacity(0.62))
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: DiscoverHomeMetrics.chartRowHeight,
               alignment: .leading)
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        guard showsAlbum else { return track.artistLine }
        let album = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
        guard album.count > 0 else { return track.artistLine }
        return "\(track.artistLine) · \(album)"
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
