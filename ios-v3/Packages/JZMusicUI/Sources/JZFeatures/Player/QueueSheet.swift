import SwiftUI
import JZCore
import JZUI

@MainActor
struct QueueSheet: View {
    private let model: PlayerModel
    @Environment(\.dismiss) private var dismiss

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if showsUpcoming {
                upcomingSection
            }
            List {
                ForEach(Array(model.queue.enumerated()), id: \.offset) { index, track in
                    row(index: index, track: track)
                }
            }
            .listStyle(.plain)
            .jzListBackground()
        }
    }

    // MARK: - 即将播放 · 心动模式（T11：点播/移出都走引擎命令，不自己改队列）

    private var showsUpcoming: Bool {
        model.mode == .heartbeat
            && (!model.heartbeatUpcoming.isEmpty || model.isHeartbeatPlanning)
    }

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(HeartbeatCopy.queueUpcomingHeader)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("sheet.queue.upcoming")
            if model.heartbeatUpcoming.isEmpty {
                HStack(spacing: Spacing.s) {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Palette.accent)
                    Text(HeartbeatCopy.queueUpcomingEmpty)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("sheet.queue.upcoming.empty")
                }
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.xs)
            } else {
                ForEach(Array(model.heartbeatUpcoming.enumerated()),
                        id: \.element.track.id) { index, pick in
                    upcomingRow(index: index, pick: pick)
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
    }

    private func upcomingRow(index: Int, pick: HeartbeatPick) -> some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(pick.track.title)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                Text(pick.reasonText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sheet.queue.upcoming.row.\(index)")

            Button {
                Task {
                    await model.playUpcoming(pick.track.id)
                    dismiss()
                }
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "play.fill")
                    Text(HeartbeatCopy.queuePlayNow)
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, Spacing.s)
                .frame(minHeight: QueueMetrics.hitSide)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HeartbeatCopy.queuePlayNow)
            .accessibilityIdentifier("sheet.queue.upcoming.play.\(index)")

            Button {
                Task { await model.dislikeUpcoming(pick.track.id) }
            } label: {
                Image(systemName: "xmark")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .frame(width: QueueMetrics.hitSide, height: QueueMetrics.hitSide)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HeartbeatCopy.dislikeAccessibility(pick.track.title))
            .accessibilityIdentifier("sheet.queue.upcoming.dislike.\(index)")
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Text("播放列表")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("sheet.queue")
            Text(originText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Text("关闭")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sheet.queue.close")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.l)
        .padding(.bottom, Spacing.s)
    }

    private func row(index: Int, track: DisplayedTrack) -> some View {
        let isCurrent = index == model.currentIndex
        return Button {
            Task {
                await model.playRow(at: index)
                dismiss()
            }
        } label: {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(track.title)
                        .font(Typography.body)
                        .foregroundStyle(isCurrent ? Palette.accent : Palette.primaryText)
                        .lineLimit(1)
                    Text(track.artistLine)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
            }
            .contentShape(Rectangle())
            .padding(.vertical, Spacing.xs)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sheet.queue.row.\(index)")
    }

    private var originText: String {
        guard let origin = model.state.queue?.origin else { return "" }
        return Self.originLabel(origin)
    }

    private static func originLabel(_ origin: QueueOrigin) -> String {
        switch origin {
        case .search: return "来自搜索"
        case .chart: return "来自榜单"
        case .playlist: return "来自歌单"
        case .artist: return "来自歌手"
        case .album: return "来自专辑"
        case .favorites: return "来自收藏"
        case .recent: return "来自最近播放"
        case .downloads: return "来自下载"
        case .myPlaylists: return "来自我的歌单"
        case .discover: return "来自发现"
        case .recognize: return "来自识曲"
        case .heartbeat: return "来自心动"
        case .restore: return "来自断点续播"
        case .unknown: return "来源未知"
        }
    }
}

private enum QueueMetrics {
    static let hitSide: CGFloat = 44
}
