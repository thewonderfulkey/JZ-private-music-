import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 发现页 B 站榜模块（S2；D-09 第 9 位：网易热歌之后、歌单广场之前）：
/// 标题「Bilibili全站音乐榜」+ 期数/更新副标题（`BiliPeriodRules.moduleMeta`，不写死星期/期号）+
/// 官方 rank 行（rank/封面/歌名/歌手/热度）+ 3 行/页分页（旧版节奏，20 首 → 7 页、末页 2 行、第三位空）+
/// 点行整列队列（`origin: .chart`，不是当前页 3 首）+ 查看全部 → 整页。
///
/// 显隐/失败/旧内容提示全部由 `DiscoverSectionDisplay` 决定（见 `DiscoverScreen`/策略表）：
/// - loading / 无缓存失败 / 空 → 策略 `.hidden` → 本视图不渲染（D-14：主屏不露失败噪音、无标题/占位/重试）；
/// - 有旧内容刷新失败 → 策略 `.content(notice:)` → 通用 notice 行 + 本视图旧块（不露失败行）。
@MainActor
struct DiscoverHomeBilibiliSection: View {
    let page: BiliChartPage
    let repository: any DiscoverRepositoryProtocol
    let player: PlayerModel
    let favorites: FavoriteModel

    /// 模块只展示前 `DiscoverLimits.bilibiliModule`（21）行；全站实测 20 行 → 20 行，不补行。
    private var shownItems: [BiliChartItem] {
        Array(page.items.prefix(DiscoverLimits.bilibiliModule))
    }

    /// 展示身份唯一映射：`BiliRowRules.track(from:)`（不自行构造 `DisplayedTrack`）。
    private var shownTracks: [DisplayedTrack] {
        shownItems.map { BiliRowRules.track(from: $0) }
    }

    /// 「第234期 · 每周五更新」；两期间隔非 7 天 → 「第N期 · M月D日更新」（规则在 B 线）。
    private var metaText: String {
        BiliPeriodRules.moduleMeta(period: page.period,
                                   publishedAt: page.publishedAt,
                                   previousPublishedAt: page.previousPublishedAt)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            DiscoverHomeHeader(title: DiscoverCopy.bilibiliTitle,
                               meta: metaText,
                               viewAllIdentifier: "discover.viewAll.bilibiliChart") {
                BiliChartScreen(repository: repository, player: player, favorites: favorites)
            }
            DiscoverPagedRows(count: shownItems.count,
                              rowHeight: DiscoverHomeMetrics.chartRowHeight,
                              pagerIdentifier: "discover.bilibili.pager") { index in
                rowView(shownItems[index],
                        track: shownTracks[index],
                        isLast: index == shownItems.count - 1)
            }
        }
    }

    /// 行：rank 取官方 `item.rank`（不按 index 重算）+ 封面 + 歌名 + 歌手（原串逐字一致）+ 热度；
    /// 点行 = 整列（当前展示 20 首）队列、当前项 = 点中行、`origin: .chart`（不重算官方 rank）。
    private func rowView(_ item: BiliChartItem, track: DisplayedTrack, isLast: Bool) -> some View {
        Button {
            Task { await player.play(from: shownTracks, tapped: track.id, origin: .chart) }
        } label: {
            DiscoverHomeChartRow(rank: item.rank,
                                 track: track,
                                 trailingText: DiscoverCopy.biliHeatText(item.heat),
                                 showsAlbum: true)
        }
        // 旧版模块行整行 `.press`；B 站保留热度为右侧尾部（替代 play 三角）。
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("discover.bilibili.row")
        .accessibilityLabel(DiscoverCopy.biliRowLabel(rank: item.rank,
                                                      title: track.title,
                                                      artist: track.artistLine,
                                                      heat: item.heat))
        .padding(.horizontal, Spacing.l)
        .overlay(alignment: .bottom) {
            if !isLast {
                Divider()
                    .overlay(Palette.secondaryText.opacity(0.18))
                    .padding(.horizontal, Spacing.l)
                    .allowsHitTesting(false)
            }
        }
    }
}
