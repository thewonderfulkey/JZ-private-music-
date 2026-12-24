import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 我的歌单整页（M8-6 IMP）：发现页「我的歌单」→ 查看全部，或从别处 push 到达。
///
/// - 全部已导入歌单行（52 封面 + 名称 + `N 首 · 平台全名[ · 创建者]` + chevron）；点行进详情；
/// - 空态引导 + 「去导入」按钮 + 工具栏「导入」（直接进 `ImportPlaylistScreen`，唯一导入入口的同一页面）；
/// - 只读 `PlaylistImportModel.summaries` 投影（引擎 `updates()` 驱动）；不构造引擎/不读文件/不联网；
/// - 删除只在详情与导入页（旧版一致；本页不做左滑/长按）。
@MainActor
public struct MyPlaylistsScreen: View {
    private let model: PlaylistImportModel
    private let player: PlayerModel
    private let favorites: FavoriteModel
    @State private var openedPlaylist: ImportedPlaylistSummary?

    public init(model: PlaylistImportModel, player: PlayerModel, favorites: FavoriteModel) {
        self.model = model
        self.player = player
        self.favorites = favorites
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if model.summaries.isEmpty {
                    emptyState
                } else {
                    ForEach(model.summaries) { summary in
                        JZRowShell(identifier: "myPlaylists.row",
                                   accessibilityLabel: rowAccessibilityLabel(summary),
                                   delaysAction: true,
                                   action: { openedPlaylist = summary }) {
                            MyPlaylistRow(summary: summary)
                        }
                        .accessibilityHint("打开歌单")
                    }
                }
            }
            .padding(.top, Spacing.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(PlaylistImportCopy.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ImportPlaylistScreen(model: model)
                } label: {
                    Text(PlaylistImportCopy.importButton)
                        .font(Typography.body)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("myPlaylists.import")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.myPlaylists")
        .navigationDestination(item: $openedPlaylist) { summary in
            ImportedPlaylistDetailScreen(playlistID: summary.id,
                                         model: model,
                                         player: player,
                                         favorites: favorites)
        }
        .task { await model.start() }
    }

    private func rowAccessibilityLabel(_ summary: ImportedPlaylistSummary) -> String {
        "\(summary.name)，\(summary.songCount) 首，\(summary.platformDisplayName)"
    }

    // MARK: - 空态（旧版文案：还没有导入歌单 / 在「设置 → 导入歌单」里粘贴分享链接）

    private var emptyState: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "music.note.list")
                .font(Typography.heroSymbol)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(PlaylistImportCopy.emptyTitle)
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.primaryText)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("myPlaylists.empty")
            Text(PlaylistImportCopy.emptyDescription)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("myPlaylists.empty.description")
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
            .accessibilityIdentifier("myPlaylists.empty.import")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.xxxl)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

/// 我的歌单行（旧版 `MyPlaylistRow`）：52 封面 + 名称 + `N 首 · 平台全名[ · 创建者]` + chevron。
@MainActor
struct MyPlaylistRow: View {
    let summary: ImportedPlaylistSummary

    var body: some View {
        HStack(spacing: Spacing.m) {
            artwork
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(summary.name)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                Text(summary.metaLine)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.s)
            Image(systemName: "chevron.right")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 72)
        .padding(.vertical, Spacing.xs)
        .padding(.horizontal, Spacing.l)
        .contentShape(Rectangle())
    }

    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous)
                .fill(Palette.surface)
            RemoteImage(urlString: summary.coverURL, contentMode: .fill)
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous))
        .accessibilityHidden(true)
    }
}
