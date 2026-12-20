import SwiftUI
import JZCore
import JZUI

/// 常驻迷你播放条（旧版 `MiniPlayerBar` v2.4.234 对齐；C6）：只读 `PlayerModel`，命令一律经模型转给 engine。
/// - 浮卡：`Palette.surface`、圆角 `miniCornerRadius`（12）、左右外边距 `miniHorizontalInset`（8）、高 `miniHeight`（56）；
/// - 卡片底部 `miniProgressHeight`（2pt）进度线：`primaryText` 8% 轨 + `Palette.accent` 已播；
/// - 内容：整条左侧 Button（`player.mini`，封面 + 歌名/副行）→ 收藏 → 上一首 → 播放/暂停 → 下一首
///   （4 键与左侧按钮是兄弟，绝不嵌套，点心形/切歌不会触发行打开）；解析中播放键显示 `ProgressView`；
/// - 各按钮 `Haptics`：收藏（`FavoriteButton` 内）、上一/下一 `trackChange`、播放/暂停 `playbackToggle`；
/// - 进场/退场 `.move(edge: .bottom) + .opacity`（Reduce Motion 只淡入淡出），动画由 RootShellView 统一驱动；
/// - 所有调参值读 `tuning?.values.chrome`，缺省回落 `VisualTuningValues.default.chrome`。
@MainActor
public struct MiniPlayerBar: View {
    private let player: PlayerModel
    private let favorites: FavoriteModel
    private let onOpenPlayer: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(player: PlayerModel, favorites: FavoriteModel,
                onOpenPlayer: @escaping () -> Void = {}) {
        self.player = player
        self.favorites = favorites
        self.onOpenPlayer = onOpenPlayer
    }

    public var body: some View {
        VStack(spacing: 0) {
            if let track = player.current {
                bar(track)
                    .transition(barTransition)
            }
        }
        // 进场/退场动画（旧版 `Tokens.Motion.miniPlayer = spring(0.34, 0.86)`；Reduce Motion 短淡入）。
        .animation(miniAnimation, value: player.current != nil)
    }

    // MARK: - 调参（缺省 = 旧版实际参数）

    private var chrome: ChromeVisualTuning {
        let _ = dynamicTypeSize
        return tuning?.values.chrome ?? VisualTuningValues.default.chrome
    }

    private var barTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }

    private var miniAnimation: Animation {
        if reduceMotion {
            return .easeOut(duration: MiniPlayerMetrics.reduceFade)
        }
        return .spring(response: MotionPolicies.miniPlayerResponse,
                       dampingFraction: MotionPolicies.miniPlayerDamping)
    }

    private var isResolving: Bool {
        let phase = player.state.phase
        return phase == .resolving || phase == .loading
    }

    // MARK: - 卡片

    private func bar(_ track: DisplayedTrack) -> some View {
        let metrics = chrome
        let contentHeight = CGFloat(max(metrics.miniHeight - metrics.miniProgressHeight, 0))
        let cornerRadius = CGFloat(metrics.miniCornerRadius)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                openButton(track, metrics: metrics)
                FavoriteButton(isFavorite: favorites.isFavorite(track.id),
                               identifier: "player.mini.favorite") {
                    Task { await favorites.toggle(track) }
                }
                previousButton(metrics: metrics)
                playButton(metrics: metrics)
                nextButton(metrics: metrics)
            }
            .padding(.leading, Spacing.s)
            .padding(.trailing, Spacing.xs)
            .frame(minHeight: contentHeight)
            progressLine(metrics: metrics)
        }
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .shadow(color: Color.black.opacity(MiniPlayerMetrics.shadowOpacity),
                radius: MiniPlayerMetrics.shadowRadius,
                x: 0,
                y: MiniPlayerMetrics.shadowY)
        .padding(.horizontal, CGFloat(metrics.miniHorizontalInset))
        .padding(.vertical, MiniPlayerMetrics.verticalInset)
    }

    // MARK: - 左侧整条：打开播放页

    private func openButton(_ track: DisplayedTrack, metrics: ChromeVisualTuning) -> some View {
        Button(action: open) {
            HStack(spacing: Spacing.s) {
                cover(track, metrics: metrics)
                titles(track, metrics: metrics)
                Spacer(minLength: Spacing.xs)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel("打开播放页")
        .accessibilityIdentifier("player.mini")
    }

    private func open() {
        onOpenPlayer()
        player.openPlayer()
    }

    private func cover(_ track: DisplayedTrack, metrics: ChromeVisualTuning) -> some View {
        let side = CGFloat(metrics.miniCoverSide)
        return ZStack {
            RoundedRectangle(cornerRadius: MiniPlayerMetrics.coverRadius, style: .continuous)
                .fill(Palette.background)
            RemoteImage(urlString: track.coverURL,
                        identifier: "player.mini.cover",
                        contentMode: .fill)
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: MiniPlayerMetrics.coverRadius,
                                    style: .continuous))
    }

    private func titles(_ track: DisplayedTrack, metrics: ChromeVisualTuning) -> some View {
        VStack(alignment: .leading, spacing: MiniPlayerMetrics.titleSpacing) {
            Text(track.title)
                .font(TuningFont.font(family: .system,
                                      size: metrics.miniTitleSize,
                                      weight: .semibold,
                                      textStyle: .subheadline))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
            Text(subtitle(track))
                .font(TuningFont.font(family: .system,
                                      size: metrics.miniSubtitleSize,
                                      weight: .regular,
                                      textStyle: .caption1))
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

    // MARK: - 右侧四键

    private func previousButton(metrics: ChromeVisualTuning) -> some View {
        Button {
            Haptics.trackChange()
            Task { await player.previous() }
        } label: {
            transportIcon("backward.fill", side: CGFloat(metrics.miniButtonSide))
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel("上一首")
        .accessibilityIdentifier("player.mini.prev")
    }

    private func nextButton(metrics: ChromeVisualTuning) -> some View {
        Button {
            Haptics.trackChange()
            Task { await player.next() }
        } label: {
            transportIcon("forward.fill", side: CGFloat(metrics.miniButtonSide))
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel("下一首")
        .accessibilityIdentifier("player.mini.next")
    }

    private func transportIcon(_ systemImage: String, side: CGFloat) -> some View {
        Image(systemName: systemImage)
            .font(Typography.subtitle.weight(.medium))
            .foregroundStyle(Palette.primaryText)
            .frame(width: side, height: side)
            .contentShape(Rectangle())
    }

    private func playButton(metrics: ChromeVisualTuning) -> some View {
        let side = CGFloat(metrics.miniButtonSide)
        return Button {
            Haptics.playbackToggle()
            Task { await player.toggle() }
        } label: {
            Group {
                if isResolving {
                    ProgressView()
                        .tint(Palette.accent)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(Typography.body.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                }
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
        .accessibilityIdentifier("player.mini.toggle")
    }

    // MARK: - 底部进度线

    private func progressLine(metrics: ChromeVisualTuning) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.primaryText.opacity(MiniPlayerMetrics.trackOpacity))
                Capsule()
                    .fill(Palette.accent)
                    .frame(width: proxy.size.width * player.progress)
            }
        }
        .frame(height: CGFloat(metrics.miniProgressHeight))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum MiniPlayerMetrics {
    static let verticalInset: CGFloat = 4
    static let shadowOpacity: Double = 0.08
    static let shadowRadius: CGFloat = 6
    static let shadowY: CGFloat = 2
    static let titleSpacing: CGFloat = 2
    static let coverRadius: CGFloat = Radius.artwork
    static let trackOpacity: Double = 0.08
    static let reduceFade: Double = 0.15
}
