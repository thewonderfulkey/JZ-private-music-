import SwiftUI
import JZCore
import JZUI

/// 播放页 4 快捷键：收藏 / 下载 / 歌词·封面 / 音源（等宽 4 项、图标上文字下）。
/// - 收藏：`player.favorite`，`Haptics.favorite()` + `bouncy(favoriteBounceDuration)` + 已收藏填充朱砂；label「收藏/已收藏」。
/// - 下载：`player.download`，`downloads.open(track:)`。
/// - 歌词/封面：`player.quick.lyrics`，切换由 PlayerScreen 带 `panelSwap` 动画执行。
/// - 音源：`player.source`，打开音源详情 sheet。
@MainActor
struct QuickActionsRow: View {
    private let model: PlayerModel
    private let favorites: FavoriteModel
    private let downloads: DownloadModel
    private let showsLyrics: Bool
    private let onToggleLyrics: () -> Void
    private let onSource: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: PlayerModel,
         favorites: FavoriteModel,
         downloads: DownloadModel,
         showsLyrics: Bool,
         onToggleLyrics: @escaping () -> Void,
         onSource: @escaping () -> Void) {
        self.model = model
        self.favorites = favorites
        self.downloads = downloads
        self.showsLyrics = showsLyrics
        self.onToggleLyrics = onToggleLyrics
        self.onSource = onSource
    }

    private var p: PlayerVisualTuning { tuning?.values.player ?? PlayerVisualTuning() }
    private var iconHeight: CGFloat { CGFloat(max(p.favoriteSize, p.quickIconSize)) }
    private var itemHeight: CGFloat { max(PlayerLayout.tapSide, CGFloat(p.quickHeight)) }

    var body: some View {
        HStack(spacing: 0) {
            favoriteButton
            downloadButton
            lyricsButton
            sourceButton
        }
        .padding(.horizontal, PlayerLayout.quickMargin)
    }

    // MARK: - 四项

    private var favoriteButton: some View {
        let track = model.current
        let isFavorite = track.map { favorites.isFavorite($0.id) } ?? false
        return quickButton(icon: isFavorite ? "heart.fill" : "heart",
                           iconSize: p.favoriteSize,
                           label: isFavorite ? "已收藏" : "收藏",
                           tint: isFavorite ? Palette.accent : Color.white.opacity(PlayerLayout.quickIconOpacity),
                           identifier: "player.favorite",
                           accessibilityLabel: isFavorite ? "已收藏" : "收藏",
                           bounceValue: reduceMotion ? 0 : (isFavorite ? 1 : 0),
                           enabled: true) {
            guard let track else { return }
            Haptics.favorite()
            if reduceMotion {
                Task { await favorites.toggle(track) }
            } else {
                _ = withAnimation(.bouncy(duration: MotionPolicies.favoriteBounceDuration)) {
                    Task { await favorites.toggle(track) }
                }
            }
        }
    }

    private var downloadButton: some View {
        let track = model.current
        let downloaded = track.map { isDownloaded($0) } ?? false
        return quickButton(icon: downloaded ? "arrow.down.circle.fill" : "arrow.down.circle",
                           iconSize: p.quickIconSize,
                           label: downloaded ? "已下载" : "下载",
                           tint: Color.white.opacity(PlayerLayout.quickIconOpacity),
                           identifier: "player.download",
                           accessibilityLabel: downloaded ? "已下载" : "下载",
                           bounceValue: reduceMotion ? 0 : (downloaded ? 1 : 0),
                           enabled: track != nil) {
            guard let track else { return }
            downloads.open(track: track)
        }
    }

    private var lyricsButton: some View {
        quickButton(icon: showsLyrics ? "text.alignleft" : "quote.bubble",
                    iconSize: p.quickIconSize,
                    label: showsLyrics ? "封面" : "歌词",
                    tint: Color.white.opacity(PlayerLayout.quickIconOpacity),
                    identifier: "player.quick.lyrics",
                    accessibilityLabel: showsLyrics ? "回到封面" : "看歌词",
                    bounceValue: reduceMotion ? 0 : (showsLyrics ? 1 : 0),
                    enabled: true,
                    action: onToggleLyrics)
    }

    private var sourceButton: some View {
        quickButton(icon: "antenna.radiowaves.left.and.right",
                    iconSize: p.quickIconSize,
                    label: "音源",
                    tint: Color.white.opacity(PlayerLayout.quickIconOpacity),
                    identifier: "player.source",
                    accessibilityLabel: "音源详情",
                    bounceValue: 0,
                    enabled: model.current != nil) {
            onSource()
        }
    }

    // MARK: - 单项

    private func quickButton(icon: String,
                             iconSize: Double,
                             label: String,
                             tint: Color,
                             identifier: String,
                             accessibilityLabel: String,
                             bounceValue: Int,
                             enabled: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: CGFloat(p.quickLabelTopGap)) {
                Image(systemName: icon)
                    .font(TuningFont.font(family: .system, size: iconSize,
                                          weight: .regular, textStyle: .body))
                    .foregroundStyle(tint)
                    .frame(height: iconHeight)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .symbolEffect(.bounce, options: .nonRepeating, value: bounceValue)
                Text(label)
                    .font(TuningFont.font(family: .system, size: p.quickLabelSize,
                                          weight: .regular, textStyle: .caption2))
                    .foregroundStyle(Color.white.opacity(PlayerLayout.quickLabelOpacity))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: itemHeight)
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : .snappy, value: bounceValue)
            .opacity(enabled ? 1 : 0.35)
        }
        .buttonStyle(.jzPress)
        .disabled(!enabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }

    private func isDownloaded(_ track: DisplayedTrack) -> Bool {
        downloads.items.contains { $0.track.id == track.id && $0.status == .completed }
    }
}
