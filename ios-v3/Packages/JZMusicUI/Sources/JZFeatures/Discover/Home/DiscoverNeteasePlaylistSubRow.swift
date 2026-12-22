import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 首页「歌单广场」模块下的网易歌单子行（S2；平行兄弟块，紧跟 `playlistSquare` section 之后）。
///
/// 只渲染 `DiscoverSubRowSnapshot.display`（已由 `DiscoverSubRowDisplayPolicy` 算好，Home 不自判显隐/空/失败）：
/// - `.skeleton`：3 张横滑卡骨架（`discover.skeleton.neteasePlaylists`）；
/// - `.failure(reason)`：失败行（`reason` 来自 `FailureCopy.discoverNeteasePlaylistReason`，含「网易歌单暂时取不到」）
///   + 重试（`discover.neteasePlaylist.retry`）+ 关闭（`discover.neteasePlaylist.close`；仅本次会话、不持久化、
///   不影响酷我卡片与广场网易来源）；
/// - `.content(notice)`：旧内容刷新失败时先 `discover.neteasePlaylist.notice` + 重试，再保留 8 张卡；
///   正常 8 张横滑卡（封面 + 名称 + `N 首` / `网易歌单`）→ 点卡进网易歌单详情。
///
/// 说明：酷我广场 section 无内容（骨架/失败）时本块仍作为兄弟块渲染（D15c：酷我卡片在、网易子行失败行；
/// `JZ_DISCOVER_FAIL=all` 时子行失败行也出现）。关闭后引擎 `.dismissed` → `visibleSubRows` 过滤 → 本块不渲染。
@MainActor
struct DiscoverHomeNeteasePlaylistSubRow: View {
    let subRow: DiscoverSubRowSnapshot
    let repository: any DiscoverRepositoryProtocol
    let player: PlayerModel
    let favorites: FavoriteModel
    let onRetry: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        block
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var block: some View {
        switch subRow.display {
        case .skeleton:
            DiscoverHomeNeteasePlaylistSkeleton()
        case .failure(let reason):
            DiscoverHomeNeteasePlaylistFailureRow(reason: reason,
                                                  onRetry: onRetry,
                                                  onDismiss: onDismiss)
        case .content(let notice):
            contentBlock(notice: notice)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func contentBlock(notice: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if let notice {
                DiscoverListNoticeRow(message: notice,
                                      showsRetry: true,
                                      identifierPrefix: "discover.neteasePlaylist") {
                    onRetry()
                }
                .padding(.horizontal, Spacing.l)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.m) {
                    ForEach(Array(subRow.items.prefix(DiscoverLimits.neteasePlaylistModuleCards))) { item in
                        cardLink(item)
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.never)
        }
    }

    private func cardLink(_ item: PlaylistSummary) -> some View {
        NavigationLink {
            NeteasePlaylistDetailScreen(playlistID: item.id,
                                        fallbackName: item.name,
                                        fallbackCoverURL: item.coverURL,
                                        fallbackSongCount: item.songCount,
                                        fallbackCreator: item.creator,
                                        repository: repository,
                                        player: player,
                                        favorites: favorites)
        } label: {
            DiscoverHomeNeteasePlaylistCard(summary: item)
        }
        .buttonStyle(.jzPressSubtle)
        .accessibilityIdentifier("discover.neteasePlaylist.card")
        .accessibilityLabel("\(item.name) \(DiscoverCopy.neteasePlaylistCardMeta(item.songCount))")
    }
}

/// 子行横滑卡（132 方封面 + 名称 2 行 + `N 首` / `网易歌单`；不显示播放量/创建者）。
@MainActor
struct DiscoverHomeNeteasePlaylistCard: View {
    let summary: PlaylistSummary

    private var meta: String {
        DiscoverCopy.neteasePlaylistCardMeta(summary.songCount)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.row)
                    .fill(Palette.surface)
                RemoteImage(urlString: summary.coverURL, contentMode: .fill)
            }
            .frame(width: DiscoverHomeMetrics.squareCardSide,
                   height: DiscoverHomeMetrics.squareCardSide)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            Text(summary.name)
                .font(Typography.cardTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: DiscoverHomeMetrics.squareCardSide, alignment: .leading)
            Text(meta)
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
        .frame(width: DiscoverHomeMetrics.squareCardSide, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 子行骨架：3 张 132 方卡（静态灰块、无动画；`discover.skeleton.neteasePlaylists` 供缓存首帧断言无骨架）。
@MainActor
private struct DiscoverHomeNeteasePlaylistSkeleton: View {
    private var blockFill: Color {
        Palette.secondaryText.opacity(0.16)
    }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    RoundedRectangle(cornerRadius: Radius.row)
                        .fill(blockFill)
                        .frame(width: DiscoverHomeMetrics.squareCardSide,
                               height: DiscoverHomeMetrics.squareCardSide)
                    RoundedRectangle(cornerRadius: Spacing.xs)
                        .fill(blockFill)
                        .frame(width: DiscoverHomeMetrics.skeletonCardLineWidth,
                               height: DiscoverHomeMetrics.skeletonLineHeight)
                    RoundedRectangle(cornerRadius: Spacing.xs)
                        .fill(blockFill)
                        .frame(width: DiscoverHomeMetrics.skeletonCardShortLineWidth,
                               height: DiscoverHomeMetrics.skeletonLineHeight)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.l)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在加载")
        .accessibilityIdentifier("discover.skeleton.neteasePlaylists")
    }
}

/// 子行失败行（仅失败/空数据时由策略给出 `.failure(reason)`）：
/// `reason` = 「网易歌单暂时取不到：<真实原因>」+ 重试 + 关闭（X）；关闭按钮只在这里出现。
@MainActor
private struct DiscoverHomeNeteasePlaylistFailureRow: View {
    let reason: String
    let onRetry: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            Image(systemName: "exclamationmark.triangle")
                .font(Typography.body)
                .foregroundStyle(Palette.warning)
                .accessibilityHidden(true)
            Text(reason)
                .font(Typography.subtitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .accessibilityIdentifier("discover.failure.neteasePlaylists")
            Spacer(minLength: Spacing.s)
            Button(action: onRetry) {
                Text(FailureCopy.retry)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: 44)
                    .padding(.horizontal, Spacing.s)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("discover.neteasePlaylist.retry")
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel(DiscoverCopy.neteasePlaylistDismiss)
            .accessibilityIdentifier("discover.neteasePlaylist.close")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .padding(.horizontal, Spacing.l)
    }
}
