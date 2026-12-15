import SwiftUI
import JZCore
import JZUI

/// 每块独立骨架（FR-HOME-002/005）：静态圆角块、无动画；缓存命中时不会出现。
/// 形状按 section 选，identifier 供 UI 用例断言「内容就绪后骨架消失」。
@MainActor
struct DiscoverSkeletonBlock: View {
    let sectionID: DiscoverSectionID

    private var blockFill: Color { Palette.secondaryText.opacity(0.16) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            // Banner 无模块标题（标题来自图片上的真实 caption）→ 不画标题占位条，只画 148 高卡骨架。
            if sectionID != .banner {
                RoundedRectangle(cornerRadius: Radius.row)
                    .fill(blockFill)
                    .frame(width: DiscoverHomeMetrics.skeletonTitleWidth,
                           height: DiscoverHomeMetrics.skeletonTitleHeight)
            }
            shape
        }
        .padding(.horizontal, Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在加载")
        .accessibilityIdentifier("discover.skeleton.\(sectionID.rawValue)")
    }

    @ViewBuilder
    private var shape: some View {
        switch sectionID {
        case .artists:
            HStack(alignment: .top, spacing: Spacing.m) {
                ForEach(0..<5, id: \.self) { _ in
                    VStack(spacing: Spacing.xs) {
                        Circle()
                            .fill(blockFill)
                            .frame(width: DiscoverHomeMetrics.artistSide,
                                   height: DiscoverHomeMetrics.artistSide)
                        RoundedRectangle(cornerRadius: Radius.row)
                            .fill(blockFill)
                            .frame(width: DiscoverHomeMetrics.artistCardWidth,
                                   height: DiscoverHomeMetrics.skeletonLineHeight)
                    }
                }
            }
        case .recentPlays:
            HStack(alignment: .top, spacing: Spacing.m) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        RoundedRectangle(cornerRadius: Radius.row)
                            .fill(blockFill)
                            .frame(width: DiscoverHomeMetrics.recentCardSide,
                                   height: DiscoverHomeMetrics.recentCardSide)
                        RoundedRectangle(cornerRadius: Radius.row)
                            .fill(blockFill)
                            .frame(width: DiscoverHomeMetrics.skeletonCardLineWidth,
                                   height: DiscoverHomeMetrics.skeletonLineHeight)
                    }
                }
            }
        case .newReleases:
            RoundedRectangle(cornerRadius: Radius.card)
                .fill(blockFill)
                .frame(width: DiscoverHomeMetrics.newCardWidth,
                       height: DiscoverHomeMetrics.newCardHeight)
        case .banner:
            RoundedRectangle(cornerRadius: Radius.card)
                .fill(blockFill)
                .frame(height: DiscoverHomeMetrics.bannerHeight)
        case .kuwoHot, .neteaseHot:
            VStack(spacing: Spacing.s) {
                ForEach(0..<4, id: \.self) { _ in
                    HStack(spacing: Spacing.m) {
                        RoundedRectangle(cornerRadius: Radius.row)
                            .fill(blockFill)
                            .frame(width: DiscoverHomeMetrics.chartRankWidth,
                                   height: DiscoverHomeMetrics.skeletonLineHeight)
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            RoundedRectangle(cornerRadius: Radius.row)
                                .fill(blockFill)
                                .frame(width: DiscoverHomeMetrics.skeletonRowTitleWidth,
                                       height: DiscoverHomeMetrics.skeletonLineHeight)
                            RoundedRectangle(cornerRadius: Radius.row)
                                .fill(blockFill)
                                .frame(width: DiscoverHomeMetrics.skeletonRowMetaWidth,
                                       height: DiscoverHomeMetrics.skeletonLineHeight)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: DiscoverHomeMetrics.skeletonRowHeight)
                }
            }
        case .playlistSquare:
            HStack(alignment: .top, spacing: Spacing.m) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        RoundedRectangle(cornerRadius: Radius.row)
                            .fill(blockFill)
                            .frame(width: DiscoverHomeMetrics.squareCardSide,
                                   height: DiscoverHomeMetrics.squareCardSide)
                        RoundedRectangle(cornerRadius: Radius.row)
                            .fill(blockFill)
                            .frame(width: DiscoverHomeMetrics.skeletonCardLineWidth,
                                   height: DiscoverHomeMetrics.skeletonLineHeight)
                        RoundedRectangle(cornerRadius: Radius.row)
                            .fill(blockFill)
                            .frame(width: DiscoverHomeMetrics.skeletonCardShortLineWidth,
                                   height: DiscoverHomeMetrics.skeletonLineHeight)
                    }
                }
            }
        default:
            RoundedRectangle(cornerRadius: Radius.row)
                .fill(blockFill)
                .frame(height: DiscoverHomeMetrics.skeletonGenericHeight)
        }
    }
}
