import SwiftUI
import JZCore
import JZUI

/// 播放队列弹层（M8-6 T1 回旧版可见结构）：头部 + 即将播放（心动模式）+ 紧凑队列行。
///
/// 行（旧版 `NowPlayingView.row` 对齐）：序号/播放柱 20 + 44 封面 + 标题 15（当前行 semibold/朱砂）+
/// 歌手 13 + 尾部时长 11 / 当前「正在播放·已暂停」胶囊；行内 6×8 padding，行距 4，横向 8；
/// 整行走 `JZRowButton`（`delaysAction: false`：旧版队列点即跳转并关闭，不等 0.30s）→ 亮带覆盖整行；
/// 不再用 `List` 默认 inset，封面走 `TrackArtwork`。
@MainActor
struct QueueSheet: View {
    private let model: PlayerModel
    @Environment(\.dismiss) private var dismiss
    @State private var positioned = false

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if showsUpcoming {
                upcomingSection
            }
            // 旧版口径：进弹层就定位当前曲；定位完成前队列区保持隐藏，避免先露出头部再跳。
            ScrollViewReader { proxy in
                queueList
                    .opacity(positioned ? 1 : 0)
                    .onAppear { position(proxy) }
            }
        }
        .onDisappear { positioned = false }
    }

    private func position(_ proxy: ScrollViewProxy) {
        let target = model.currentIndex
        guard model.queue.indices.contains(target) else {
            positioned = true
            return
        }
        // LazyVStack 首帧可能还没布局出目标行：主线程下一帧先滚一次，再隔一帧定位后显示。
        DispatchQueue.main.async {
            proxy.scrollTo(target, anchor: .center)
            DispatchQueue.main.async {
                proxy.scrollTo(target, anchor: .center)
                withAnimation(.easeOut(duration: MotionPolicies.queueSheetRevealDuration)) {
                    positioned = true
                }
            }
        }
    }

    // MARK: - 队列行（旧版可见结构 + 整行亮带）

    private var queueList: some View {
        ScrollView {
            LazyVStack(spacing: QueueMetrics.rowSpacing) {
                ForEach(Array(model.queue.enumerated()), id: \.offset) { index, track in
                    row(index: index, track: track)
                        .id(index)
                }
                Color.clear.frame(height: Spacing.s)
            }
            .padding(.horizontal, QueueMetrics.listHorizontalInset)
        }
        .scrollIndicators(.hidden)
    }

    private func row(index: Int, track: DisplayedTrack) -> some View {
        let isCurrent = index == model.currentIndex
        return JZRowButton(identifier: "sheet.queue.row.\(index)",
                           accessibilityLabel: "\(index + 1) \(track.title)，\(track.artistLine)",
                           delaysAction: false,
                           feedback: .diffuse,
                           action: {
                               Task {
                                   await model.playRow(at: index)
                                   dismiss()
                               }
                           }) {
            HStack(spacing: Spacing.s) {
                leadingMarker(index: index, isCurrent: isCurrent)
                TrackArtwork(track: track,
                             side: QueueMetrics.coverSide,
                             cornerRadius: Radius.artwork)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: QueueMetrics.titleSpacing) {
                    Text(track.title)
                        .font(Typography.subtitle.weight(isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? Palette.accent : Palette.primaryText)
                        .lineLimit(1)
                    Text(track.artistLine)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: Spacing.s)
                trailing(isCurrent: isCurrent, track: track)
            }
            .padding(.vertical, QueueMetrics.rowVerticalInset)
            .padding(.horizontal, QueueMetrics.rowHorizontalInset)
            .frame(minHeight: QueueMetrics.rowMinHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityHint(isCurrent ? "正在播放" : "轻点跳到这里")
    }

    @ViewBuilder
    private func leadingMarker(index: Int, isCurrent: Bool) -> some View {
        Group {
            if isCurrent {
                if model.isPlaying {
                    QueuePlayingBars()
                } else {
                    Image(systemName: "pause.fill")
                        .font(Typography.micro.weight(.bold))
                        .foregroundStyle(Palette.accent)
                }
            } else {
                Text("\(index + 1)")
                    .font(Typography.micro.monospacedDigit())
                    .foregroundStyle(Palette.secondaryText.opacity(0.72))
                    .lineLimit(1)
            }
        }
        .frame(width: QueueMetrics.indexWidth)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func trailing(isCurrent: Bool, track: DisplayedTrack) -> some View {
        if isCurrent {
            Text(model.isPlaying ? "正在播放" : "已暂停")
                .font(Typography.micro.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, QueueMetrics.badgeVerticalInset)
                .background(Capsule().fill(Palette.accent.opacity(QueueMetrics.badgeFillOpacity)))
        } else {
            Text(QueueFormatting.duration(track.duration))
                .font(Typography.micro.monospacedDigit())
                .foregroundStyle(Palette.secondaryText.opacity(0.72))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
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
            .buttonStyle(.jzPress)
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
            .buttonStyle(.jzPress)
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
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sheet.queue.close")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.l)
        .padding(.bottom, Spacing.s)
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

/// 旧版 `QueuePlayingBars`：当前播放行左侧三根低柱，播放时错峰上下跳动（Reduce Motion 静态）。
private struct QueuePlayingBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false
    private let heights: [CGFloat] = [7, 13, 9]

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(Palette.accent)
                    .frame(width: 2.5, height: heights[index])
                    .scaleEffect(y: reduceMotion ? 1 : (animate ? 1 : 0.45), anchor: .bottom)
                    .animation(reduceMotion ? nil
                               : .easeInOut(duration: MotionPolicies.queueBarDurationBase
                                                + Double(index) * MotionPolicies.queueBarDurationStep)
                                    .repeatForever(autoreverses: true)
                                    .delay(Double(index) * MotionPolicies.queueBarDelayStep),
                               value: animate)
            }
        }
        .frame(width: 16, height: 14, alignment: .bottom)
        .onAppear {
            guard !reduceMotion else { return }
            animate = true
        }
        .accessibilityHidden(true)
    }
}

private enum QueueFormatting {
    static func duration(_ seconds: TimeInterval) -> String {
        guard seconds > 0 else { return "--:--" }
        let total = Int(seconds.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private enum QueueMetrics {
    static let hitSide: CGFloat = 44
    static let coverSide: CGFloat = 44
    static let indexWidth: CGFloat = 20
    static let rowMinHeight: CGFloat = 56
    static let rowVerticalInset: CGFloat = 6
    static let rowHorizontalInset: CGFloat = 16
    static let rowSpacing: CGFloat = 4
    /// 行亮带必须铺满整行到屏幕边（与收藏页 SongRow 一致），列表不再留 8pt 外边距。
    static let listHorizontalInset: CGFloat = 0
    static let titleSpacing: CGFloat = 3
    static let badgeVerticalInset: CGFloat = 3
    static let badgeFillOpacity: Double = 0.14
}
