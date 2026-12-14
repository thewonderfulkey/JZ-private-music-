import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct DiscoverPlaceholder: View {
    private let searchModel: SearchModel
    private let player: PlayerModel
    private let favorites: FavoriteModel
    private let recent: any RecentPlayRecording
    private let downloads: DownloadModel?

    public init(searchModel: SearchModel, player: PlayerModel,
                favorites: FavoriteModel, recent: any RecentPlayRecording,
                downloads: DownloadModel? = nil) {
        self.searchModel = searchModel
        self.player = player
        self.favorites = favorites
        self.recent = recent
        self.downloads = downloads
    }

    public var body: some View {
        VStack(spacing: Spacing.l) {
            NavigationLink {
                SearchScreen(model: searchModel, favorites: favorites, downloads: downloads) { visible, tapped in
                    // 点行 = 当前结果列整列队列（FR-PLAY-003）；取整列，不取单曲
                    Task { await player.play(from: visible, tapped: tapped, origin: .search) }
                }
            } label: {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Palette.secondaryText)
                    Text("搜歌名、歌手、专辑")
                        .font(Typography.body)
                        .foregroundStyle(Palette.secondaryText)
                    Spacer()
                }
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.m)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.entry")
            .padding(.horizontal, Spacing.m)

            NavigationLink {
                RecentPlaysScreen(store: recent) { visible, tapped in
                    Task { await player.play(from: visible, tapped: tapped, origin: .recent) }
                }
            } label: {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(Palette.accent)
                    Text("最近播放")
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.m)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("recent.entry")
            .padding(.horizontal, Spacing.m)

            Spacer()

            VStack(spacing: Spacing.s) {
                Image(systemName: "sparkles")
                    .font(Typography.heroSymbol)
                    .foregroundStyle(Palette.accent)
                Text("发现")
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("screen.discover")
                Text("发现页 M6 实现")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            Spacer()
        }
        .padding(.top, Spacing.m)
        .background(Palette.background)
        .navigationTitle("发现")
        .navigationBarTitleDisplayMode(.inline)
    }
}
