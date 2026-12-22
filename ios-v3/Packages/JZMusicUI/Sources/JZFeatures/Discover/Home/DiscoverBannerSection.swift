import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 发现页 Banner 区块（S2；FR-HOME-001/002/003/014）：
/// 真实网易首页 Banner 图（`RemoteImage`，`BannerRules.maxPixel`）+ 真实标题（`BannerRules.caption`，
/// 为空/泛化词时不显示任何假文案）+ page dots + 4s 自动轮播（`BannerRules.autoAdvanceSec`；单张不轮播；
/// Reduce Motion 下不自动位移）+ 点卡进网易歌单详情（只对带 playlistID 的项；无 playlistID 不显示链接）。
///
/// 显隐/空/失败/旧内容提示全部由 `DiscoverSectionDisplay` 决定（见 `DiscoverScreen`/策略表）：
/// 无缓存失败/空 → 不渲染本视图；有旧 Banner 刷新失败 → 上方通用 notice 行 + 本视图旧内容。
@MainActor
struct DiscoverHomeBannerSection: View {
    let items: [BannerItem]
    let repository: any DiscoverRepositoryProtocol
    let player: PlayerModel
    let favorites: FavoriteModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    /// 再套一次 `BannerRules.usable`（唯一过滤口径）：无图/非歌单目标不显示、不产生死入口。
    private var banners: [BannerItem] {
        BannerRules.usable(items)
    }

    var body: some View {
        TabView(selection: $index) {
            ForEach(Array(banners.enumerated()), id: \.element.id) { offset, item in
                bannerCard(item, offset: offset)
                    .tag(offset)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: DiscoverHomeMetrics.bannerHeight)
        .overlay(alignment: .bottom) {
            pageDots
        }
        .padding(.horizontal, Spacing.l)
        .task(id: BannerAutoAdvanceKey(count: banners.count, reduceMotion: reduceMotion)) {
            await runAutoAdvance()
        }
    }

    // MARK: - 卡片

    @ViewBuilder
    private func bannerCard(_ item: BannerItem, offset: Int) -> some View {
        let caption = BannerRules.caption(item)
        if let playlistID = item.playlistID {
            NavigationLink {
                NeteasePlaylistDetailScreen(playlistID: playlistID,
                                            fallbackName: caption ?? "",
                                            repository: repository,
                                            player: player,
                                            favorites: favorites)
            } label: {
                cardContent(item, caption: caption, offset: offset)
            }
            .buttonStyle(.jzPressSubtle)
            .accessibilityLabel(DiscoverCopy.bannerCardLabel(caption: caption,
                                                             index: offset,
                                                             count: banners.count))
            .accessibilityIdentifier("discover.banner.card")
        } else {
            cardContent(item, caption: caption, offset: offset)
                .accessibilityLabel(DiscoverCopy.bannerCardLabel(caption: caption,
                                                                 index: offset,
                                                                 count: banners.count))
                .accessibilityIdentifier("discover.banner.card")
        }
    }

    private func cardContent(_ item: BannerItem, caption: String?, offset: Int) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urlString: item.imageURL,
                        contentMode: .fill,
                        maxPixel: BannerRules.maxPixel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            if let caption {
                LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.55)],
                               startPoint: .center, endPoint: .bottom)
                Text(caption)
                    .font(Typography.subtitle)
                    .fontWeight(.medium)
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                    .padding(.horizontal, Spacing.s)
                    .padding(.bottom, Spacing.s)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card))
    }

    // MARK: - 页码点 + 自动轮播

    @ViewBuilder
    private var pageDots: some View {
        if BannerRules.shouldAutoAdvance(count: banners.count) {
            HStack(spacing: DiscoverHomeMetrics.bannerDotSpacing) {
                ForEach(banners.indices, id: \.self) { position in
                    Capsule()
                        .fill(position == index ? Color.white : Color.white.opacity(0.45))
                        .frame(width: position == index
                               ? DiscoverHomeMetrics.bannerDotCurrentWidth
                               : DiscoverHomeMetrics.bannerDotWidth,
                               height: DiscoverHomeMetrics.bannerDotHeight)
                }
            }
            .padding(.bottom, Spacing.s)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DiscoverCopy.bannerPageLabel(current: index, count: banners.count))
            .accessibilityIdentifier("discover.banner.page")
        }
    }

    /// 4s 自动轮播：仅多张（`BannerRules.shouldAutoAdvance`）且未开启 Reduce Motion 时循环；
    /// 单张不动；Reduce Motion 下不启动（不自动位移），手动横滑仍可用。
    /// 用 `.task(id:)` + `Task.sleep(for:)`（不建 `Timer`、不在视图写 4s 数字，G01）。
    private func runAutoAdvance() async {
        guard BannerRules.shouldAutoAdvance(count: banners.count), !reduceMotion else { return }
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: .seconds(BannerRules.autoAdvanceSec))
            } catch {
                return
            }
            guard !Task.isCancelled, !reduceMotion else { return }
            withAnimation(.easeInOut) {
                index = BannerRules.advanced(from: index, count: banners.count)
            }
        }
    }
}

/// `.task(id:)` 的 key：张数或 Reduce Motion 变化时重建任务（开启 Reduce Motion 立即停自动轮播）。
private struct BannerAutoAdvanceKey: Hashable {
    let count: Int
    let reduceMotion: Bool
}
