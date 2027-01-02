import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页固定头部容器（T52；M8-26 从 DownloadsScreen.swift 拆出以满足 G06 文件行数上限）：
@MainActor
struct DownloadHeaderContainer: View {
    private let model: DownloadModel
    private let state: HeaderScrollCollapseState
    private let focus: FocusState<Bool>.Binding
    private let onPlayAll: () -> Void
    private let onShuffle: () -> Void
    private let onLocate: () -> Void
    /// 大标题「下载」的自然行高（随动态字体缩放；用于随进度连续压缩其布局高度）。
    @ScaledMetric(relativeTo: .largeTitle) private var pageTitleHeight: CGFloat = 41

    init(model: DownloadModel,
         state: HeaderScrollCollapseState,
         focus: FocusState<Bool>.Binding,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void,
         onLocate: @escaping () -> Void) {
        self.model = model
        self.state = state
        self.focus = focus
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
        self.onLocate = onLocate
    }

    private var headerCollapse: CGFloat {
        state.collapse
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if headerCollapse < 1 {
                collapsingPageTitle
            }
            // T60：头部始终渲染（与 `FavoritesHeaderContainer` 同构）。
            // 旧 M8-7 的 `if !focus.wrappedValue` 会在点搜索框时整块卸载头图/操作行：
            // 图标消失且上方布局高度突变导致点击瞬间卡顿（老板 2026-12-28 群录屏）。
            DownloadHeader(model: model, collapse: headerCollapse)
                .padding(.bottom, collapseSpacing(expanded: Spacing.m, compact: Spacing.s))
            DownloadActionBar(
                onPlayAll: onPlayAll,
                onShuffle: onShuffle,
                onLocate: onLocate
            )
            .padding(.bottom, collapseSpacing(expanded: Spacing.m, compact: Spacing.s))
            DownloadSearchRow(model: model, focus: focus)
        }
        .padding(.top, collapseSpacing(expanded: Spacing.xs, compact: Spacing.s))
        .padding(.bottom, Spacing.s)
        .background(Palette.background)
    }

    /// 大标题随进度逐帧变小（高度按自然行高连续压缩、字号做等比缩小、末段淡出）；到 1 时由外层移除。
    private var collapsingPageTitle: some View {
        Text("下载")
            .font(Typography.pageTitle)
            .foregroundStyle(Palette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: true, vertical: true)
            .scaleEffect(titleScale, anchor: .bottomLeading)
            .opacity(titleOpacity)
            .frame(height: pageTitleHeight * (1 - headerCollapse), alignment: .bottomLeading)
            .clipped()
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, collapseSpacing(expanded: Spacing.m, compact: 0))
            .accessibilityIdentifier("downloads.title")
    }

    /// 与布局压缩同比例缩放（缩放后高度 = 剩余布局高度），避免被裁切；到 1 时正好缩没。
    private var titleScale: CGFloat {
        1 - headerCollapse
    }

    /// 标题先随滚动缩小，末段（0.7→1）再淡出：观感是“越滑越小，小到一定程度才变没”。
    private var titleOpacity: CGFloat {
        1 - CGFloat(DownloadHeaderScrollPolicy.smoothstep(Double(headerCollapse), from: 0.7, to: 1.0))
    }

    /// 头部各段间距随进度连续插值（展开 Spacing.m → 紧凑 Spacing.s，避免阈值切换跳一下）。
    private func collapseSpacing(expanded: CGFloat, compact: CGFloat) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.lerp(Double(expanded), Double(compact), Double(headerCollapse)))
    }
}

