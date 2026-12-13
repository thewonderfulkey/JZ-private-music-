import SwiftUI
import JZCore
import JZUI

@MainActor
public struct DiscoverPlaceholder: View {
    private let searchModel: SearchModel
    private let player: PlayerModel

    public init(searchModel: SearchModel, player: PlayerModel) {
        self.searchModel = searchModel
        self.player = player
    }

    public var body: some View {
        VStack(spacing: Spacing.l) {
            NavigationLink {
                SearchScreen(model: searchModel) { visible, tapped in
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

            Spacer()

            VStack(spacing: Spacing.s) {
                Image(systemName: "sparkles")
                    .font(.system(size: 40, weight: .light))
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
