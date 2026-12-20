import SwiftUI
import JZCore
import JZUI

/// 心动模式理由条（M7-S2）：仅在 `PlayerModel.mode == .heartbeat` 时由 `PlayerScreen` 显示。
///
/// 口径（计划 §8.3 / G25 R3）：
/// - 理由/规划中/默认文案/不感兴趣全部来自 `HeartbeatCopy` 与引擎快照，视图不写理由/降级字面量；
/// - 提示 `player.heartbeat.notice` 仅在引擎给出非空 notice 时渲染（不静默、不无限转圈）；
/// - 不感兴趣只发命令 `model.dislikeCurrent()`，下一首由引擎/`PlaybackEngine` 决定（T11）。
/// - 播放页为固定深色沉浸页：这里只改深色可读性（白 0.72 / 白 0.10 胶囊），标识与文案不变。
@MainActor
struct HeartbeatStrip: View {
    private let model: PlayerModel

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: "sparkles")
                .font(Typography.micro.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                reasonLine
                if let notice = model.heartbeatNotice {
                    Text(notice)
                        .font(Typography.micro)
                        .foregroundStyle(Color.white.opacity(0.52))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("player.heartbeat.notice")
                }
            }
            Spacer(minLength: Spacing.xs)
            dislikeButton
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.heartbeat.strip")
    }

    private var reasonLine: some View {
        HStack(spacing: Spacing.xs) {
            if model.isHeartbeatPlanning {
                ProgressView()
                    .controlSize(.mini)
                    .tint(Color.white.opacity(0.55))
                    .accessibilityLabel(HeartbeatCopy.planning)
                    .accessibilityIdentifier("player.heartbeat.planning")
            }
            Text(reasonText)
                .font(Typography.caption)
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityIdentifier("player.heartbeat.reason")
        }
    }

    private var dislikeButton: some View {
        Button {
            Haptics.trackChange()
            Task { await model.dislikeCurrent() }
        } label: {
            Text(HeartbeatCopy.dislike)
                .font(Typography.micro.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.62))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.10)))
                .frame(minHeight: PlayerLayout.tapSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(HeartbeatCopy.dislike)
        .accessibilityHint("减少这首歌和这位歌手的推荐，并跳到下一首")
        .accessibilityIdentifier("player.heartbeat.dislike")
    }

    private var reasonText: String {
        if let reason = model.heartbeatReasonText, !reason.isEmpty { return reason }
        return model.isHeartbeatPlanning ? HeartbeatCopy.planning : HeartbeatCopy.stripDefault
    }
}
