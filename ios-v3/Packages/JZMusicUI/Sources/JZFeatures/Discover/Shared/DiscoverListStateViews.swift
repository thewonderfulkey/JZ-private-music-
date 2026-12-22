import SwiftUI
import JZCore
import JZUI

/// 列表页统一失败/空态（文字只来自 `FailureCopy`；重试按钮默认标识 `discover.list.retry`）。
/// `identifierPrefix` 默认 `"discover.list"`（S1 页面不变）；B 站整页传 `"discover.bili"` → `discover.bili.failure` / `.retry`。
public struct DiscoverListFailureView: View {
    private let reason: String
    private let symbol: String
    private let identifierPrefix: String
    private let onRetry: () -> Void

    public init(reason: String,
                symbol: String = "exclamationmark.triangle",
                identifierPrefix: String = "discover.list",
                onRetry: @escaping () -> Void) {
        self.reason = reason
        self.symbol = symbol
        self.identifierPrefix = identifierPrefix
        self.onRetry = onRetry
    }

    public var body: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(Typography.largeSymbol)
                .foregroundStyle(symbol == "exclamationmark.triangle" ? Palette.warning : Palette.secondaryText)
                .accessibilityHidden(true)
            Text(reason)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("\(identifierPrefix).failure")
            Button(FailureCopy.retry) {
                onRetry()
            }
            .jzPrimaryButton()
            .accessibilityIdentifier("\(identifierPrefix).retry")
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 行内非阻塞提示（刷新失败保留旧内容 / 定位反馈 / 子行 stale）：文案只来自 `FailureCopy` / `DiscoverCopy`；
/// 只有刷新失败提示才带重试按钮（默认 `discover.list.retry`），定位提示不带。
/// `identifierPrefix` 默认 `"discover.list"`（S1/详情页不变）；B 站整页传 `"discover.bili"`；
/// 网易歌单子行传 `"discover.neteasePlaylist"`（notice / retry）。
public struct DiscoverListNoticeRow: View {
    private let message: String
    private let showsRetry: Bool
    private let identifierPrefix: String
    private let onRetry: () -> Void

    public init(message: String,
                showsRetry: Bool = false,
                identifierPrefix: String = "discover.list",
                onRetry: @escaping () -> Void = {}) {
        self.message = message
        self.showsRetry = showsRetry
        self.identifierPrefix = identifierPrefix
        self.onRetry = onRetry
    }

    public var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "info.circle")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(message)
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .accessibilityIdentifier("\(identifierPrefix).notice")
            Spacer(minLength: Spacing.s)
            if showsRetry {
                retryButton
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    private var retryButton: some View {
        Button {
            onRetry()
        } label: {
            Text(FailureCopy.retry)
                .font(Typography.caption)
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.xs)
                .frame(minHeight: DiscoverListMetrics.minimumHitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("\(identifierPrefix).retry")
    }
}

public enum DiscoverGridSkeletonStyle: Equatable, Sendable {
    case cover
    case avatar
}

/// 三列网格骨架（歌单广场 / 歌手大全加载中）：只用令牌色块，不闪整屏遮罩。
public struct DiscoverGridSkeleton: View {
    private let style: DiscoverGridSkeletonStyle
    private let count: Int

    public init(style: DiscoverGridSkeletonStyle,
                count: Int = DiscoverListMetrics.skeletonGridCount) {
        self.style = style
        self.count = count
    }

    public var body: some View {
        LazyVGrid(columns: DiscoverGridLayout.columns, spacing: Spacing.m) {
            ForEach(0..<count, id: \.self) { _ in
                cell
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .accessibilityHidden(true)
    }

    private var blockFill: Color {
        Palette.secondaryText.opacity(DiscoverListMetrics.skeletonFillOpacity)
    }

    @ViewBuilder
    private var cell: some View {
        switch style {
        case .cover:
            VStack(alignment: .leading, spacing: Spacing.xs) {
                RoundedRectangle(cornerRadius: Radius.row)
                    .fill(blockFill)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                RoundedRectangle(cornerRadius: Spacing.xs)
                    .fill(blockFill)
                    .frame(height: DiscoverListMetrics.skeletonBarHeight)
                RoundedRectangle(cornerRadius: Spacing.xs)
                    .fill(blockFill)
                    .frame(width: Spacing.xl, height: DiscoverListMetrics.skeletonBarThinHeight)
            }
        case .avatar:
            VStack(spacing: Spacing.xs) {
                Circle()
                    .fill(blockFill)
                    .frame(width: DiscoverListMetrics.artistAvatarSide,
                           height: DiscoverListMetrics.artistAvatarSide)
                RoundedRectangle(cornerRadius: Spacing.xs)
                    .fill(blockFill)
                    .frame(width: Spacing.xl * 3, height: DiscoverListMetrics.skeletonBarHeight)
                RoundedRectangle(cornerRadius: Spacing.xs)
                    .fill(blockFill)
                    .frame(width: Spacing.xl * 2, height: DiscoverListMetrics.skeletonBarThinHeight)
            }
        }
    }
}
