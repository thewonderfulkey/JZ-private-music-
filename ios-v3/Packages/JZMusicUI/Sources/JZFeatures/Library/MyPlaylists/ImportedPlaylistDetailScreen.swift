import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 已导入歌单详情（M8-6 IMP）：发现模块卡片 / 我的歌单整页 → 详情。
///
/// - 复用 `DiscoverListScaffold`：hero（96 封面 + 歌名 + `N 首 · 平台全名 · 创建者`）+ 播放全部/随机/
///   本页搜索/定位/计数；行=`SongRow`（旧版 `rank 01`+封面+标题/副行+平台短胶囊+时长+心形）；
///   点行 / 播放全部 / 随机都走 `PlayerModel`，队列 = 当前可见列，`origin: .myPlaylists`；
/// - 旧版行名次 = 当前可见列序号 +1（本页搜索后重排 1..N）→ `usesVisibleOrdinalRanks: true`；
/// - 详情零网络、零刷新请求（`onRetry`/`onRefresh` 为空操作；数据只来自引擎快照投影）；
/// - 删除：右上垃圾桶 + 二次确认；成功后 `dismiss()`（`onChanged` 由 `PlaylistImportModel` 回调，
///   发现模块随引擎重读刷新）；失败弹 `FailureCopy` 文案；不影响收藏、下载与当前播放队列；
/// - 歌单不存在（被删/旧 ID）：空态“这个歌单已经不在了 / 回设置里重新导入一次” + 去导入入口。
@MainActor
public struct ImportedPlaylistDetailScreen: View {
    private let playlistID: String
    private let model: PlaylistImportModel
    private let player: PlayerModel
    private let favorites: FavoriteModel

    @Environment(\.dismiss) private var dismiss
    @State private var showsDeleteConfirm = false
    @State private var isDeleting = false

    public init(playlistID: String,
                model: PlaylistImportModel,
                player: PlayerModel,
                favorites: FavoriteModel) {
        self.playlistID = playlistID
        self.model = model
        self.player = player
        self.favorites = favorites
    }

    /// 只认当前 id 的快照：`current` 还停在别的歌单时不误显示。
    private var playlist: ImportedPlaylist? {
        guard model.current?.id == playlistID else { return nil }
        return model.current
    }

    private var hasLoadedCurrent: Bool {
        model.selectedID == playlistID && model.currentLoaded
    }

    public var body: some View {
        content
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(playlist?.name ?? PlaylistImportCopy.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    deleteButton
                }
            }
            .confirmationDialog(PlaylistImportCopy.deleteConfirmTitle(playlist?.name ?? PlaylistImportCopy.title),
                                isPresented: $showsDeleteConfirm,
                                titleVisibility: .visible) {
                Button(PlaylistImportCopy.deleteConfirmAction, role: .destructive) {
                    Task { await deletePlaylist() }
                }
                Button(PlaylistImportCopy.cancelAction, role: .cancel) {}
            } message: {
                Text(PlaylistImportCopy.deleteConfirmMessage)
            }
            .alert(FailureCopy.failed, isPresented: deleteFailurePresented) {
                Button("好", role: .cancel) {
                    model.clearAlert()
                }
            } message: {
                Text(model.alertText ?? "")
            }
            .task(id: playlistID) {
                await model.open(playlistID)
            }
    }

    // MARK: - 内容三态：详情 / 加载中 / 歌单不存在

    @ViewBuilder
    private var content: some View {
        if let playlist {
            scaffold(playlist)
        } else if isDeleting || !hasLoadedCurrent {
            loadingState
        } else {
            missingState
        }
    }

    private func scaffold(_ playlist: ImportedPlaylist) -> some View {
        DiscoverListScaffold(
            hero: { collapse in
                ImportedPlaylistHero(name: playlist.name,
                                     metaText: playlist.metaLine,
                                     coverURL: playlist.effectiveCoverURL,
                                     collapse: collapse)
            },
            phase: .ready,
            tracks: playlist.displayTracks,
            notice: nil,
            rowIdentifier: "myPlaylistDetail.row",
            favoriteIdentifier: "myPlaylistDetail.row.favorite",
            favorites: favorites,
            player: player,
            origin: .myPlaylists,
            identifierPrefix: "myPlaylistDetail",
            usesVisibleOrdinalRanks: true,
            // hero meta 已有「N 首 · 平台 · 创建者」→ 未筛选不重复计数行；本页搜索筛选后才显示「筛选后 · 全部 N 首」。
            countText: { shown, total, isFiltering in
                isFiltering ? DiscoverCopy.listCount(shown: shown, total: total) : nil
            },
            onRetry: {},
            onRefresh: {}
        )
    }

    private var loadingState: some View {
        VStack(spacing: Spacing.m) {
            ProgressView()
                .tint(Palette.accent)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var missingState: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "music.note.list")
                .font(Typography.heroSymbol)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(PlaylistImportCopy.missingTitle)
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.primaryText)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("myPlaylistDetail.missing")
            Text(PlaylistImportCopy.missingDescription)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("myPlaylistDetail.missing.description")
            NavigationLink {
                ImportPlaylistScreen(model: model)
            } label: {
                Text(PlaylistImportCopy.importTitle)
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Spacing.xl)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Palette.accent))
                    .contentShape(Capsule())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("myPlaylistDetail.missing.import")
        }
        .padding(.horizontal, Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 删除

    @ViewBuilder
    private var deleteButton: some View {
        if let playlist, !isDeleting {
            Button(role: .destructive) {
                showsDeleteConfirm = true
            } label: {
                Image(systemName: "trash")
                    .font(Typography.body)
                    .foregroundStyle(Palette.danger)
            }
            .accessibilityLabel(Text(PlaylistImportCopy.deleteAccessibilityLabel(playlist.name)))
            .accessibilityIdentifier("myPlaylistDetail.delete")
        }
    }

    private func deletePlaylist() async {
        guard !isDeleting else { return }
        isDeleting = true
        let removed = await model.remove(id: playlistID)
        if removed {
            dismiss()
        } else {
            isDeleting = false
        }
    }

    /// 删除失败弹窗：`alertText` 非空即展示；关闭时清掉（避免残留到下个页面）。
    private var deleteFailurePresented: Binding<Bool> {
        Binding(get: { model.alertText != nil },
                set: { showing in
                    if !showing { model.clearAlert() }
                })
    }
}

/// 导入歌单详情 hero（旧版 `MyPlaylistDetailView` 版式）：96 方头图 + 歌名 + `N 首 · 平台全名 · 创建者`。
/// 封面用同一 `RemoteImage` 管线（`effectiveCoverURL` 为空时统一占位，槽位固定 96 不跳）。
/// 已导入歌单详情的固定 hero（T54）：封面 96→28、圆角连续收缩；文字两态交叉淡变
/// （展开：名称 + meta；紧凑：名称 · meta 单行），标识只在激活层暴露正式 id。
private struct ImportedPlaylistHero: View {
    let name: String
    let metaText: String
    let coverURL: String?
    let collapse: CGFloat

    init(name: String, metaText: String, coverURL: String?, collapse: CGFloat = 0) {
        self.name = name
        self.metaText = metaText
        self.coverURL = coverURL
        self.collapse = min(max(collapse, 0), 1)
    }

    private func lerp(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.lerp(Double(from), Double(to), Double(collapse)))
    }

    private var coverSide: CGFloat {
        lerp(CGFloat(DiscoverLimits.myPlaylistCoverSide), DiscoverListMetrics.compactArtworkSide)
    }

    private var coverRadius: CGFloat {
        lerp(Radius.row, Radius.artwork)
    }

    var body: some View {
        HStack(alignment: .top, spacing: lerp(Spacing.m, Spacing.s)) {
            ZStack {
                RoundedRectangle(cornerRadius: coverRadius, style: .continuous)
                    .fill(Palette.surface)
                RemoteImage(urlString: coverURL, contentMode: .fill)
            }
            .frame(width: coverSide, height: coverSide)
            .clipShape(RoundedRectangle(cornerRadius: coverRadius, style: .continuous))
            .accessibilityHidden(true)

            HeaderCollapseTextBlock(
                collapse: collapse,
                compactHeight: DiscoverListMetrics.compactTextHeight,
                estimatedExpandedHeight: CGFloat(DiscoverLimits.myPlaylistCoverSide),
                expanded: { expandedText },
                compact: { compactLine }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var expandedText: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(name)
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .accessibilityIdentifier(collapse < 0.5 ? "screen.myPlaylistDetail"
                                                          : "screen.myPlaylistDetail.expanded")
            Text(metaText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(2)
                .accessibilityIdentifier(collapse < 0.5 ? "myPlaylistDetail.meta"
                                                          : "myPlaylistDetail.meta.expanded")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(name)
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .layoutPriority(1)
                .accessibilityIdentifier(collapse >= 0.5 ? "screen.myPlaylistDetail"
                                                           : "screen.myPlaylistDetail.compact")
            Text("·")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(metaText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier(collapse >= 0.5 ? "myPlaylistDetail.meta"
                                                           : "myPlaylistDetail.meta.compact")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
