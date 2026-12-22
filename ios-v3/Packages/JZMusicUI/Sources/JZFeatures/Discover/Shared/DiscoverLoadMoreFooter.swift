import SwiftUI
import JZCore
import JZUI

/// 列表尾部「加载更多」统一 footer（歌单广场 / 歌手大全 / 歌手页共用）：
/// - 自动翻页（歌单广场、歌手大全）：`hasMore` 为真且空闲时显示页尾 spinner，出现即触发 `onMore`；
/// - 手动翻页（歌手页）：`hasMore` 为真且空闲时显示「显示更多」按钮（`manualMoreTitle`），不走 onAppear；
/// - 翻页失败：文案（来自 `FailureCopy` 或 `DiscoverCopy.artistMoreFailed`）+ 重试（`discover.list.retry`）；
/// - 到底：`endText`（`endIdentifier`：`discover.square.end` / `discover.artists.end` / `discover.artist.allLoaded`）。
public struct DiscoverLoadMoreFooter: View {
    private let progressText: String?
    private let progressIdentifier: String
    private let failureText: String?
    private let isLoadingMore: Bool
    private let hasMore: Bool
    private let manualMoreTitle: String?
    private let manualMoreIdentifier: String?
    private let endText: String?
    private let endIdentifier: String
    private let onMore: () -> Void
    private let onRetry: () -> Void

    public init(progressText: String? = nil,
                progressIdentifier: String = "discover.list.progress",
                failureText: String? = nil,
                isLoadingMore: Bool,
                hasMore: Bool,
                manualMoreTitle: String? = nil,
                manualMoreIdentifier: String? = nil,
                endText: String? = nil,
                endIdentifier: String = "discover.list.end",
                onMore: @escaping () -> Void,
                onRetry: @escaping () -> Void) {
        self.progressText = progressText
        self.progressIdentifier = progressIdentifier
        self.failureText = failureText
        self.isLoadingMore = isLoadingMore
        self.hasMore = hasMore
        self.manualMoreTitle = manualMoreTitle
        self.manualMoreIdentifier = manualMoreIdentifier
        self.endText = endText
        self.endIdentifier = endIdentifier
        self.onMore = onMore
        self.onRetry = onRetry
    }

    public var body: some View {
        VStack(spacing: Spacing.s) {
            if let progressText {
                Text(progressText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier(progressIdentifier)
            }
            stateRow
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.m)
    }

    @ViewBuilder
    private var stateRow: some View {
        if let failureText {
            VStack(spacing: Spacing.s) {
                Text(failureText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.primaryText)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("discover.list.failure")
                retryButton
            }
        } else if isLoadingMore {
            ProgressView()
                .frame(maxWidth: .infinity)
        } else if hasMore {
            if let manualMoreTitle, let manualMoreIdentifier {
                manualButton(title: manualMoreTitle, identifier: manualMoreIdentifier)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .onAppear { onMore() }
            }
        } else if let endText {
            Text(endText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(endIdentifier)
        }
    }

    private var retryButton: some View {
        Button {
            onRetry()
        } label: {
            Text(FailureCopy.retry)
                .font(Typography.caption)
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .frame(minHeight: DiscoverListMetrics.minimumHitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("discover.list.retry")
    }

    private func manualButton(title: String, identifier: String) -> some View {
        Button {
            onMore()
        } label: {
            Text(title)
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Palette.surface)
                .clipShape(Capsule())
                .frame(minHeight: DiscoverListMetrics.minimumHitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }
}
