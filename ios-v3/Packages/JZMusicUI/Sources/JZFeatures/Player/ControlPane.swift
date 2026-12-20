import SwiftUI
import JZCore
import JZUI

/// 播放页传输行（P13-A）：模式 / 上一首 / 白圆播放键 / 下一首 / 播放列表，五等分排布。
/// - 模式 `player.mode`：图标 + 文字 `model.mode.displayName`，AX label「播放模式：X」，`Haptics.trackChange()`；
/// - 上一首 `player.prev` / 下一首 `player.next`：禁用按 `hasPrevious/hasNext`，`Haptics.trackChange()`；
/// - 播放键 `player.playpause`：白 `p.playDiameter` 圆 + 黑图标 `p.playIconSize`，解析/加载中转圈，`Haptics.playbackToggle()`；
/// - 播放列表 `player.showQueue`：图标 + 「播放列表」，打开队列 sheet。
@MainActor
struct ControlPane: View {
    private let model: PlayerModel
    private let onShowQueue: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: PlayerModel, onShowQueue: @escaping () -> Void) {
        self.model = model
        self.onShowQueue = onShowQueue
    }

    private var p: PlayerVisualTuning { tuning?.values.player ?? PlayerVisualTuning() }

    var body: some View {
        HStack(spacing: CGFloat(p.controlSpacing)) {
            modeButton
            previousButton
            playButton
            nextButton
            queueButton
        }
        .padding(.horizontal, Spacing.s)
        .frame(maxWidth: .infinity)
    }

    private var isResolvingOrLoading: Bool {
        switch model.state.phase {
        case .resolving, .loading: return true
        case .idle, .playing, .paused, .failed: return false
        }
    }

    // MARK: - 模式

    private var modeButton: some View {
        Button {
            Haptics.trackChange()
            Task { await model.cycleMode() }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: model.mode.symbolName)
                    .font(TuningFont.font(family: .system, size: p.transportIconSize,
                                          weight: .medium, textStyle: .body))
                    .foregroundStyle(Color.white.opacity(PlayerLayout.transportIconOpacity))
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                Text(model.mode.displayName)
                    .font(TuningFont.font(family: .system, size: p.transportLabelSize,
                                          weight: .regular, textStyle: .caption2))
                    .foregroundStyle(Color.white.opacity(PlayerLayout.transportLabelOpacity))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity, minHeight: ControlMetrics.sideHeight)
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : .snappy, value: model.mode)
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel("播放模式：\(model.mode.displayName)")
        .accessibilityHint("轻点切换")
        .accessibilityIdentifier("player.mode")
    }

    // MARK: - 上一首 / 下一首

    private var previousButton: some View {
        Button {
            Haptics.trackChange()
            Task { await model.previous() }
        } label: {
            transportIcon("backward.fill")
        }
        .buttonStyle(.jzPress)
        .disabled(!model.hasPrevious)
        .opacity(model.hasPrevious ? 1 : 0.35)
        .accessibilityLabel("上一首")
        .accessibilityIdentifier("player.prev")
    }

    private var nextButton: some View {
        Button {
            Haptics.trackChange()
            Task { await model.next() }
        } label: {
            transportIcon("forward.fill")
        }
        .buttonStyle(.jzPress)
        .disabled(!model.hasNext)
        .opacity(model.hasNext ? 1 : 0.35)
        .accessibilityLabel("下一首")
        .accessibilityIdentifier("player.next")
    }

    private func transportIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(TuningFont.font(family: .system, size: p.transportIconSize,
                                  weight: .medium, textStyle: .body))
            .foregroundStyle(Color.white)
            .frame(width: PlayerLayout.tapSide, height: ControlMetrics.sideHeight)
            .contentShape(Rectangle())
    }

    // MARK: - 播放 / 暂停（白圆）

    private var playButton: some View {
        let diameter = CGFloat(p.playDiameter)
        return Button {
            Haptics.playbackToggle()
            Task { await model.toggle() }
        } label: {
            ZStack {
                Circle().fill(Color.white)
                if isResolvingOrLoading {
                    ProgressView()
                        .tint(Color.black)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(TuningFont.font(family: .system, size: p.playIconSize,
                                              weight: .bold, textStyle: .title2))
                        .foregroundStyle(Color.black)
                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                }
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
            .animation(reduceMotion ? nil : .snappy, value: model.isPlaying)
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(model.isPlaying ? "暂停" : "播放")
        .accessibilityIdentifier("player.playpause")
    }

    // MARK: - 播放列表

    private var queueButton: some View {
        Button(action: onShowQueue) {
            VStack(spacing: 3) {
                Image(systemName: "list.bullet")
                    .font(TuningFont.font(family: .system, size: p.transportIconSize,
                                          weight: .medium, textStyle: .body))
                    .foregroundStyle(Color.white.opacity(PlayerLayout.transportIconOpacity))
                Text("播放列表")
                    .font(TuningFont.font(family: .system, size: p.transportLabelSize,
                                          weight: .regular, textStyle: .caption2))
                    .foregroundStyle(Color.white.opacity(PlayerLayout.transportLabelOpacity))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity, minHeight: ControlMetrics.sideHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel("播放列表")
        .accessibilityIdentifier("player.showQueue")
    }
}

private enum ControlMetrics {
    static let sideHeight: CGFloat = 56
}
