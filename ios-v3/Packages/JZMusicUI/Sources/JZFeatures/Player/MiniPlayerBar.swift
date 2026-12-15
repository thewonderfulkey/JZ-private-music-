import SwiftUI
import JZCore
import JZUI

/// 常驻迷你播放条：只读 PlayerModel，命令一律经模型转给 engine。
@MainActor
public struct MiniPlayerBar: View {
    private let player: PlayerModel
    private let favorites: FavoriteModel
    private let onOpenPlayer: () -> Void

    public init(player: PlayerModel, favorites: FavoriteModel,
                onOpenPlayer: @escaping () -> Void = {}) {
        self.player = player
        self.favorites = favorites
        self.onOpenPlayer = onOpenPlayer
    }

    public var body: some View {
        if let track = player.current {
            bar(track)
        }
    }

    private func bar(_ track: DisplayedTrack) -> some View {
        VStack(spacing: 0) {
            progressLine
            HStack(spacing: Spacing.m) {
                Button(action: open) {
                    HStack(spacing: Spacing.m) {
                        cover
                        titles(track)
                        Spacer(minLength: Spacing.s)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开播放页")
                .accessibilityIdentifier("player.mini")
                FavoriteButton(isFavorite: favorites.isFavorite(track.id),
                               identifier: "player.mini.favorite") {
                    Task { await favorites.toggle(track) }
                }
                playButton
                nextButton
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
        }
        .background(Palette.surface)
    }

    private func open() {
        onOpenPlayer()
        player.openPlayer()
    }

    private var progressLine: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Palette.background)
                Rectangle()
                    .fill(Palette.accent)
                    .frame(width: proxy.size.width * player.progress)
            }
        }
        .frame(height: MiniPlayerMetrics.progressHeight)
    }

    /// 封面：统一走 `RemoteImage`（展示身份=当前队列行的 `coverURL`；占位由 RemoteImage 自带）。
    private var cover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.row)
                .fill(Palette.background)
            RemoteImage(urlString: player.current?.coverURL,
                        identifier: "player.mini.cover",
                        contentMode: .fill)
        }
        .frame(width: MiniPlayerMetrics.coverSide, height: MiniPlayerMetrics.coverSide)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    private func titles(_ track: DisplayedTrack) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(track.title)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
            Text(subtitle(track))
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
    }

    private func subtitle(_ track: DisplayedTrack) -> String {
        if case .failed(let failure) = player.state.phase {
            return FailureCopy.message(for: failure)
        }
        return track.artistLine
    }

    private var playButton: some View {
        Button {
            Task { await player.toggle() }
        } label: {
            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                .font(Typography.body)
                .foregroundStyle(Palette.accent)
                .frame(width: MiniPlayerMetrics.buttonSide,
                       height: MiniPlayerMetrics.buttonSide)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
        .accessibilityIdentifier("player.mini.toggle")
    }

    private var nextButton: some View {
        Button {
            Task { await player.next() }
        } label: {
            Image(systemName: "forward.end.fill")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .frame(width: MiniPlayerMetrics.buttonSide,
                       height: MiniPlayerMetrics.buttonSide)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("下一首")
        .accessibilityIdentifier("player.mini.next")
    }
}

private enum MiniPlayerMetrics {
    static let coverSide: CGFloat = 40
    static let buttonSide: CGFloat = 44
    static let progressHeight: CGFloat = 3
}
