import Foundation
import SwiftUI
import JZCore
import JZUI

/// 播放页进度行（P7-A / P12-A）：自定义进度条（不用系统 Slider）。
/// - 轨道 white 0.20 / 已播白 / 圆点 `p.progressThumbSize` / 粗细 `p.progressThickness`；
/// - 拖动只预览（位置与时间实时变），松手才 `model.seek(to:)`；每 10% 给 `Haptics.scrubTick()`；
/// - 左 `player.position`（已播 m:ss）、右 `player.duration`（剩余 -m:ss）；等宽数字；
/// - 失败：`player.failure`（文案来自 FailureCopy）+ `player.retry`；解析/加载中：`player.resolving` + 播放键转圈。
@MainActor
struct ProgressPane: View {
    private let model: PlayerModel

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @State private var dragFraction: Double?
    @State private var lastTickBucket: Int?

    init(model: PlayerModel) {
        self.model = model
    }

    private var p: PlayerVisualTuning { tuning?.values.player ?? PlayerVisualTuning() }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            progressBar
            timeRow
            statusRow
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, CGFloat(p.progressTopGap))
    }

    // MARK: - 进度条

    private var progressBar: some View {
        GeometryReader { proxy in
            progressTrack(width: max(proxy.size.width, 1))
        }
        .frame(height: PlayerLayout.tapSide)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("播放进度")
        .accessibilityValue(progressAccessibilityValue)
        .accessibilityAdjustableAction { direction in
            adjustProgress(direction)
        }
        .accessibilityIdentifier("player.progress")
    }

    private func progressTrack(width: CGFloat) -> some View {
        let fraction = shownFraction
        let thickness = CGFloat(p.progressThickness)
        let thumb = CGFloat(p.progressThumbSize)
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(PlayerLayout.progressTrackOpacity))
                .frame(width: width, height: thickness)
            Capsule()
                .fill(Color.white)
                .frame(width: max(0, width * fraction), height: thickness)
            Circle()
                .fill(Color.white)
                .frame(width: thumb, height: thumb)
                .offset(x: max(0, min(width - thumb, width * fraction - thumb / 2)))
        }
        .frame(width: width, height: PlayerLayout.tapSide, alignment: .leading)
        .contentShape(Rectangle())
        .gesture(scrubGesture(width: width))
    }

    private func scrubGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard model.state.duration > 0 else { return }
                let fraction = clamp(Double(value.location.x / width))
                dragFraction = fraction
                let bucket = min(9, Int(fraction * 10))
                if bucket != lastTickBucket {
                    lastTickBucket = bucket
                    Haptics.scrubTick()
                }
            }
            .onEnded { value in
                let duration = model.state.duration
                let fraction = clamp(Double(value.location.x / width))
                dragFraction = nil
                lastTickBucket = nil
                guard duration > 0 else { return }
                Task { await model.seek(to: fraction * duration) }
            }
    }

    private func adjustProgress(_ direction: AccessibilityAdjustmentDirection) {
        let duration = model.state.duration
        guard duration > 0 else { return }
        let step = PlayerLayout.accessibilitySeekStep
        let delta = direction == .increment ? step : -step
        let target = min(max(model.state.position + delta, 0), duration)
        Task { await model.seek(to: target) }
    }

    private func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }

    // MARK: - 时间

    private var timeRow: some View {
        HStack(spacing: 0) {
            Text(shownPositionText)
                .font(timeFont)
                .foregroundStyle(Color.white.opacity(PlayerLayout.timeOpacity))
                .accessibilityIdentifier("player.position")
            Spacer(minLength: 0)
            Text(remainingText)
                .font(timeFont)
                .foregroundStyle(Color.white.opacity(PlayerLayout.timeOpacity))
                .accessibilityIdentifier("player.duration")
        }
    }

    private var timeFont: Font {
        TuningFont.font(family: .system, size: p.timeFontSize,
                        weight: .regular, textStyle: .caption1)
            .monospacedDigit()
    }

    private var shownFraction: Double {
        if let dragFraction { return dragFraction }
        return model.progress
    }

    private var shownPosition: TimeInterval {
        if let dragFraction { return dragFraction * model.state.duration }
        return model.state.position
    }

    private var shownPositionText: String {
        timeText(shownPosition)
    }

    private var remainingText: String {
        let duration = model.state.duration
        guard duration > 0 else { return "--:--" }
        return "-" + timeText(max(0, duration - shownPosition))
    }

    private var progressAccessibilityValue: String {
        let total = model.state.duration > 0 ? timeText(model.state.duration) : "--:--"
        return "\(shownPositionText) / \(total)"
    }

    private func timeText(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - 状态行：解析/加载中、失败 + 重试

    @ViewBuilder
    private var statusRow: some View {
        switch model.state.phase {
        case .resolving, .loading:
            resolvingRow
        case .failed(let failure):
            failedView(failure)
        case .idle, .playing, .paused:
            EmptyView()
        }
    }

    private var resolvingRow: some View {
        HStack(spacing: Spacing.xs) {
            ProgressView()
                .controlSize(.mini)
                .tint(Color.white.opacity(0.72))
                .accessibilityHidden(true)
            Text(resolvingText)
                .font(Typography.micro)
                .foregroundStyle(Color.white.opacity(0.62))
                .accessibilityIdentifier("player.resolving")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xs)
    }

    private var resolvingText: String {
        if model.state.phase == .loading { return PlayerCopy.loadingSource }
        return FailureCopy.downloadPreparing
    }

    private func failedView(_ failure: AppFailure) -> some View {
        VStack(spacing: Spacing.s) {
            HStack(alignment: .top, spacing: Spacing.xs) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(Typography.caption)
                    .foregroundStyle(Color.orange)
                    .accessibilityHidden(true)
                Text(FailureCopy.message(for: failure))
                    .font(Typography.caption)
                    .foregroundStyle(Color.orange)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("player.failure")
            }
            Button {
                Task { await model.toggle() }
            } label: {
                Text(FailureCopy.retry)
                    .font(Typography.caption)
            }
            .jzPrimaryButton()
            .accessibilityIdentifier("player.retry")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xs)
    }
}
