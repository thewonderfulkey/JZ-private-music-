import SwiftUI
import JZCore
import JZUI

@MainActor
struct CoverPane: View {
    private let model: PlayerModel
    private let favorites: FavoriteModel
    private let onArtist: (String) -> Void
    private let onShowLyrics: () -> Void

    init(model: PlayerModel,
         favorites: FavoriteModel,
         onArtist: @escaping (String) -> Void,
         onShowLyrics: @escaping () -> Void) {
        self.model = model
        self.favorites = favorites
        self.onArtist = onArtist
        self.onShowLyrics = onShowLyrics
    }

    var body: some View {
        VStack(spacing: Spacing.xl) {
            cover
            titles
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, Spacing.l)
    }

    /// 封面：统一走 `RemoteImage`（B 站榜行/普通行都取 `model.current?.coverURL`，展示身份=队列行快照；
    /// 加载/失败占位由 `RemoteImage` 自带）。保留 `player.cover` 标识（外层可点区域），点封面进歌词面板。
    private var cover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.card)
                .fill(Palette.surface)
            RemoteImage(urlString: model.current?.coverURL, contentMode: .fill)
        }
        .frame(width: CoverMetrics.maxSide, height: CoverMetrics.maxSide)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .contentShape(Rectangle())
        .onTapGesture(perform: onShowLyrics)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("封面")
        .accessibilityIdentifier("player.cover")
    }

    private var titles: some View {
        VStack(spacing: Spacing.s) {
            Text(model.current?.title ?? "")
                .font(Typography.playerTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .accessibilityIdentifier("player.title")
            HStack(spacing: Spacing.m) {
                Button {
                    guard let keyword = model.artistKeyword else { return }
                    onArtist(keyword)
                } label: {
                    Text(model.current?.artistLine ?? "")
                        .font(Typography.playerArtist)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .disabled(model.artistKeyword == nil)
                .accessibilityIdentifier("player.artist")
                if let track = model.current {
                    FavoriteButton(isFavorite: favorites.isFavorite(track.id),
                                   identifier: "player.favorite") {
                        Task { await favorites.toggle(track) }
                    }
                }
            }
        }
    }
}

private enum CoverMetrics {
    static let maxSide: CGFloat = 320
}
