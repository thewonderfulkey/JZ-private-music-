import SwiftUI












struct MiniPlayerBar: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library

    let onTap: () -> Void

    private var isFavorite: Bool {
        guard let song = player.currentSong else { return false }
        return library.isFavorite(song)
    }

    var body: some View {
        if let song = player.currentSong {
            HStack(spacing: Tokens.Spacing.xxs) {

                Button(action: onTap) {
                    HStack(spacing: Tokens.Spacing.xs) {
                        artwork(for: song)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(song.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text(song.singer.isEmpty ? "未知歌手" : song.singer)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel("正在播放：\(song.name)，\(song.singer)")
                .accessibilityHint("轻点打开播放页")

                favoriteButton(song)
                skipButton(systemImage: "backward.fill", label: "上一首") {
                    player.previousTrack()
                }
                playButton
                skipButton(systemImage: "forward.fill", label: "下一首") {
                    player.nextTrack()
                }
            }
            .padding(.leading, Tokens.Spacing.xs)
            .padding(.trailing, Tokens.Spacing.xxs)
            .frame(minHeight: Tokens.Size.miniPlayerHeight)


            .background(Tokens.Palette.paperElevated,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .bottom) { progressLine }
        }
    }



    private func favoriteButton(_ song: Song) -> some View {
        Button {
            Haptics.favorite()
            withAnimation(Tokens.Motion.favorite) {
                library.toggleFavorite(song)
            }
        } label: {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isFavorite ? Tokens.Palette.vermilion : Color.secondary)
                .frame(width: 38, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(isFavorite ? "取消收藏" : "收藏")
    }

    private func skipButton(systemImage: String, label: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 38, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
    }

    private var playButton: some View {
        Button {
            player.toggle()
        } label: {
            Group {
                if player.isResolving {
                    ProgressView().scaleEffect(0.7)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17, weight: .semibold))
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
        .disabled(player.isResolving)
    }



    private var progressLine: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: geo.size.width * player.displayProgress)
            }
            .frame(height: 2)
            .padding(.horizontal, 10)
            .offset(y: geo.size.height - 3)
        }
        .allowsHitTesting(false)
    }

    private func artwork(for song: Song) -> some View {
        SongArtwork(song: song, size: 40, radius: Tokens.Radius.artworkSmall)
    }
}



extension View {







    func miniPlayerBar(onTap: @escaping () -> Void) -> some View {
        modifier(MiniPlayerOverlay(onTap: onTap))
    }
}

struct MiniPlayerOverlay: ViewModifier {

    @Environment(PlayerEngine.self) private var player
    @Environment(AppRouter.self) private var router
    let onTap: () -> Void

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {

            if player.hasCurrentSong && !router.sleepPageVisible {
                ZStack(alignment: .bottom) {











                    Tokens.Palette.paper
                        .frame(height: Tokens.Size.miniPlayerHeight)
                        .frame(maxWidth: .infinity)
                        .allowsHitTesting(false)
                    MiniPlayerBar(onTap: onTap)
                        .padding(.horizontal, Tokens.Spacing.xs)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Tokens.Motion.miniPlayer, value: player.hasCurrentSong)
    }
}






struct MiniPlayerClearance: View {

    @Environment(PlayerEngine.self) private var player

    var body: some View {
        Color.clear
            .frame(height: CGFloat(MiniPlayerMetrics.listBottomInset(playing: player.hasCurrentSong)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}






struct MiniPlayerSpacer: View {

    @Environment(PlayerEngine.self) private var player

    var body: some View {
        Color.clear
            .frame(height: CGFloat(MiniPlayerMetrics.listBottomInset(playing: player.hasCurrentSong)))
            .accessibilityHidden(true)
    }
}


