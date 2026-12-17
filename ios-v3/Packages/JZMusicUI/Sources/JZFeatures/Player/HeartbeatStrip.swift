import SwiftUI
import JZCore
import JZUI

/// 心动模式理由条（M7-S2）：仅在 `PlayerModel.mode == .heartbeat` 时由 `PlayerScreen` 显示。
///
/// 口径（计划 §8.3 / G25 R3）：
/// - 理由/规划中/默认文案/不感兴趣全部来自 `HeartbeatCopy` 与引擎快照，视图不写理由/降级字面量；
/// - 提示 `player.heartbeat.notice` 仅在引擎给出非空 notice 时渲染（不静默、不无限转圈）；
/// - 不感兴趣只发命令 `model.dislikeCurrent()`，下一首由引擎/`PlaybackEngine` 决定（T11）。
@MainActor
struct HeartbeatStrip: View {
    private let model: PlayerModel

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            Image(systemName: "sparkles")
                .font(Typography.caption)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                reasonLine
                if let notice = model.heartbeatNotice {
                    Text(notice)
                        .font(Typography.micro)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("player.heartbeat.notice")
                }
            }
            Spacer(minLength: Spacing.s)
            dislikeButton
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.heartbeat.strip")
    }

    private var reasonLine: some View {
        HStack(spacing: Spacing.xs) {
            if model.isHeartbeatPlanning {
                ProgressView()
                    .controlSize(.mini)
                    .tint(Palette.accent)
                    .accessibilityLabel(HeartbeatCopy.planning)
                    .accessibilityIdentifier("player.heartbeat.planning")
            }
            Text(reasonText)
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("player.heartbeat.reason")
        }
    }

    private var dislikeButton: some View {
        Button {
            Task { await model.dislikeCurrent() }
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "hand.thumbsdown")
                Text(HeartbeatCopy.dislike)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .padding(.horizontal, Spacing.s)
            .frame(minHeight: HeartbeatStripMetrics.hitSide)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(HeartbeatCopy.dislike)
        .accessibilityIdentifier("player.heartbeat.dislike")
    }

    private var reasonText: String {
        if let reason = model.heartbeatReasonText, !reason.isEmpty { return reason }
        return model.isHeartbeatPlanning ? HeartbeatCopy.planning : HeartbeatCopy.stripDefault
    }
}

private enum HeartbeatStripMetrics {
    static let hitSide: CGFloat = 44
}
