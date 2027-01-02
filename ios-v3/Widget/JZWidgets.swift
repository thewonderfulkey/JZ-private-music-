import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents
import JZCore

/// 主屏 Widget（FR-SYS-003）：静态池按**本地日**轮换 3 首，不读主 App 数据、不需要 App Group。
///
/// - 池与轮换规则只在 `JZCore/WidgetPolicies.swift`（App/Widget 共用同一份纯函数；Widget 不自带数组）；
/// - 点击整块 → `AppLinkPolicy.widgetURL`（`jzmusic://discover`，发现页根部，不自动出声）；
/// - 时间线预排未来 7 天并预约本地次日 00:00 刷新（跨日不依赖系统是否唤醒）。
private enum WidgetMetrics {
    static let forecastDays = 7
    static let accentRed = Color(.sRGB, red: 0.69, green: 0.23, blue: 0.18)
}

private struct JZWidgetEntry: TimelineEntry {
    let date: Date
    let groupTitle: String
    let songs: [WidgetSong]
}

private struct JZWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> JZWidgetEntry {
        entry(for: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (JZWidgetEntry) -> Void) {
        completion(entry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JZWidgetEntry>) -> Void) {
        let now = Date()
        let calendar = Calendar.current
        let entries = (0..<WidgetMetrics.forecastDays).map { offset in
            entry(for: calendar.date(byAdding: .day, value: offset, to: now) ?? now)
        }
        completion(Timeline(entries: entries,
                            policy: .after(WidgetPolicies.nextRefresh(after: now))))
    }

    private func entry(for date: Date) -> JZWidgetEntry {
        JZWidgetEntry(date: date,
                      groupTitle: WidgetPolicies.groupTitle(for: date),
                      songs: WidgetPolicies.picks(for: date))
    }
}

private struct JZWidgetView: View {
    let entry: JZWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(WidgetMetrics.accentRed)
                    .frame(width: 8, height: 8)
                Text("今日精选 · \(entry.groupTitle)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            ForEach(entry.songs, id: \.self) { song in
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title)
                        .font(.footnote.weight(.medium))
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(AppLinkPolicy.widgetURL)
    }
}

struct JZMusicWidget: Widget {
    private let kind = "JZMusicWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: JZWidgetProvider()) { entry in
            JZWidgetView(entry: entry)
        }
        .configurationDisplayName("今日精选")
        .description("每天换 3 首，点开进 JZ 音乐。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - 识曲实时活动（T107；灵动岛 + 锁屏；只在 App 非 active 时由 App 发布，App 内不显示）

private enum RecognizeActivityStyle {
    static let paperBackground = Color(.sRGB, red: 0.985, green: 0.965, blue: 0.94)
}

/// 实时活动文案映射：字面量全部来自 JZCore `RecognizeCopy`（Widget 不另写一份状态口径）。
private enum RecognizeActivityText {
    static func status(_ snapshot: RecognizeActivitySnapshot) -> String {
        switch snapshot.phase {
        case .listening: return RecognizeCopy.activityListening(snapshot.remainingSeconds)
        case .resolving: return RecognizeCopy.activityResolving
        case .result: return RecognizeCopy.activityRecognized
        case .noMatch: return RecognizeCopy.activityNoMatch
        case .failed: return RecognizeCopy.activityFailed
        }
    }

    static func detail(_ snapshot: RecognizeActivitySnapshot) -> String {
        switch snapshot.phase {
        case .listening:
            return RecognizeCopy.activityListeningTotal(snapshot.totalSeconds)
        case .result:
            return snapshot.artist
        case .failed:
            let parts = [snapshot.failureTitle, snapshot.failureDetail].filter { !$0.isEmpty }
            return parts.joined(separator: " · ")
        case .resolving:
            return ""
        case .noMatch:
            return RecognizeCopy.activityNoMatchDetail
        }
    }

    static func compact(_ snapshot: RecognizeActivitySnapshot) -> String {
        switch snapshot.phase {
        case .listening: return RecognizeCopy.activityCountdown(snapshot.remainingSeconds)
        case .resolving: return RecognizeCopy.activityCompactResolving
        case .result:
            return snapshot.title.isEmpty ? RecognizeCopy.activityRecognized : snapshot.title
        case .noMatch: return RecognizeCopy.activityCompactNoMatch
        case .failed: return RecognizeCopy.activityCompactFailed
        }
    }

    static func icon(_ snapshot: RecognizeActivitySnapshot) -> String {
        switch snapshot.phase {
        case .listening: return "mic.fill"
        case .resolving: return "waveform"
        case .result: return "checkmark.circle.fill"
        case .noMatch: return "waveform.slash"
        case .failed: return "mic.slash.fill"
        }
    }

    static func progress(_ snapshot: RecognizeActivitySnapshot) -> Double {
        let total = max(1, snapshot.totalSeconds)
        let remaining = min(max(0, snapshot.remainingSeconds), total)
        return Double(total - remaining) / Double(total)
    }
}

/// T112：listening 倒计时由系统原生 `Text(timerInterval:)` / `ProgressView(timerInterval:)` 走秒，
/// App 只在阶段变化时 update 活动（不再每秒 update，避免灵动岛闪动）。
private enum RecognizeActivityTimer {
    static func range(_ snapshot: RecognizeActivitySnapshot) -> ClosedRange<Date>? {
        guard snapshot.phase == .listening, let endsAt = snapshot.listeningEndsAt else { return nil }
        let end = Date(timeIntervalSince1970: endsAt)
        let start = end.addingTimeInterval(-Double(max(1, snapshot.totalSeconds)))
        return start <= end ? start...end : nil
    }

    static func countdownText(_ snapshot: RecognizeActivitySnapshot) -> Text? {
        guard let range = range(snapshot) else { return nil }
        return Text(timerInterval: range, countsDown: true, showsHours: false)
    }
}

/// 状态行：listening 有结束时间时用原生计时（「正在识别 0:12」逐秒走，不重绘整张卡）。
private struct RecognizeActivityStatusText: View {
    let snapshot: RecognizeActivitySnapshot

    var body: some View {
        if snapshot.phase == .listening, let timer = RecognizeActivityTimer.countdownText(snapshot) {
            Text(RecognizeCopy.activityListeningPrefix) + timer
        } else {
            Text(RecognizeActivityText.status(snapshot))
        }
    }
}

/// 小卡动作行（T109/T110/T131）：动作集合/顺序只由快照 `actions` 决定，不另写阶段判断。
/// - result：播放 / 继续识别（T131 去掉收藏按钮；两者都回 App：成功结果不保活麦克风）
/// - noMatch/failed：重试（后台，45 秒窗口内复用保活会话）/ 查看结果
/// - listening/resolving：取消识别（后台）/ 查看结果
private struct RecognizeActivityActionRow: View {
    let snapshot: RecognizeActivitySnapshot

    var body: some View {
        HStack(spacing: 6) {
            ForEach(snapshot.actions, id: \.self) { action in
                actionButton(action)
            }
        }
        .font(.caption.weight(.semibold))
    }

    @ViewBuilder
    private func actionButton(_ action: RecognizeActivityAction) -> some View {
        switch action {
        case .play:
            Button(intent: PlayRecognizedIntent()) {
                Text(RecognizeCopy.activityPlay)
            }
            .buttonStyle(.borderedProminent)
            .tint(WidgetMetrics.accentRed)
        case .continueRecognition:
            // T131：成功不保活麦克风，后台不能从零起录 → 回 App 识曲页开新一轮（StartRecognitionIntent）。
            Button(intent: StartRecognitionIntent()) {
                Text(RecognizeCopy.continueRecognition)
            }
            .buttonStyle(.bordered)
            .tint(WidgetMetrics.accentRed)
        case .retry:
            Button(intent: RetryRecognitionIntent()) {
                Text(RecognizeCopy.activityRetry)
            }
            .buttonStyle(.borderedProminent)
            .tint(WidgetMetrics.accentRed)
        case .cancel:
            Button(intent: CancelRecognitionIntent()) {
                Text(RecognizeCopy.activityCancel)
            }
            .buttonStyle(.bordered)
            .tint(WidgetMetrics.accentRed)
        case .viewResult:
            if let url = AppLinkPolicy.url(for: .recognize) {
                Link(destination: url) {
                    Text(RecognizeCopy.activityViewResult)
                }
                .buttonStyle(.bordered)
                .tint(WidgetMetrics.accentRed)
            }
        }
    }
}

/// 锁屏 / 通知中心呈现（灵动岛机型也在这显示）。
/// T131：成功阶段锁屏只保留极简一行（图标 + 状态/歌名）——不再呈现结果卡/歌手行/动作行；
/// 其它阶段保持现有进度/重试卡（iOS 实时活动的锁屏与灵动岛是同一活动，无法只在灵动岛显示）。
private struct RecognizeActivityLockView: View {
    let snapshot: RecognizeActivitySnapshot

    private var detailText: String { RecognizeActivityText.detail(snapshot) }

    var body: some View {
        if snapshot.phase == .result {
            resultLine
        } else {
            progressCard
        }
    }

    /// T131：成功锁屏极简一行（图标 + 状态/歌名；无歌名回落「已识别」）。
    private var resultLine: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: RecognizeActivityText.icon(snapshot))
                .font(.title3.weight(.semibold))
                .foregroundStyle(WidgetMetrics.accentRed)
                .accessibilityHidden(true)
            Text(RecognizeCopy.activityLockLine(title: snapshot.title))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .activityBackgroundTint(RecognizeActivityStyle.paperBackground)
        .activitySystemActionForegroundColor(WidgetMetrics.accentRed)
        .widgetURL(AppLinkPolicy.url(for: .recognize))
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: RecognizeActivityText.icon(snapshot))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(WidgetMetrics.accentRed)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    RecognizeActivityStatusText(snapshot: snapshot)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if !detailText.isEmpty {
                        Text(detailText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    if snapshot.phase == .listening {
                        if let range = RecognizeActivityTimer.range(snapshot) {
                            // 不要默认的已用秒数标签（真机 r65 出现多余的「0:02」）；只留进度条。
                            ProgressView(timerInterval: range, countsDown: false) {
                                EmptyView()
                            } currentValueLabel: {
                                EmptyView()
                            }
                            .tint(WidgetMetrics.accentRed)
                        } else {
                            ProgressView(value: RecognizeActivityText.progress(snapshot))
                                .tint(WidgetMetrics.accentRed)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            RecognizeActivityActionRow(snapshot: snapshot)
        }
        .padding(16)
        .activityBackgroundTint(RecognizeActivityStyle.paperBackground)
        .activitySystemActionForegroundColor(WidgetMetrics.accentRed)
        .widgetURL(AppLinkPolicy.url(for: .recognize))
    }
}

/// 灵动岛展开底部（歌名/歌手/失败说明/进度 + 与锁屏同一动作行）。
private struct RecognizeActivityExpandedBottom: View {
    let snapshot: RecognizeActivitySnapshot

    private var detailText: String { RecognizeActivityText.detail(snapshot) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if snapshot.phase == .result, !snapshot.title.isEmpty {
                Text(snapshot.title)
                    .font(.headline)
                    .lineLimit(1)
            }
            if !detailText.isEmpty {
                Text(detailText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if snapshot.phase == .listening {
                if let range = RecognizeActivityTimer.range(snapshot) {
                    // 只留进度条（默认标签会多显示一个已用秒数「0:02」，真机 r65 所见）。
                    ProgressView(timerInterval: range, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .tint(WidgetMetrics.accentRed)
                } else {
                    ProgressView(value: RecognizeActivityText.progress(snapshot))
                        .tint(WidgetMetrics.accentRed)
                }
            }
            RecognizeActivityActionRow(snapshot: snapshot)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(AppLinkPolicy.url(for: .recognize))
    }
}

private struct RecognizeLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecognizeActivityAttributes.self) { context in
            RecognizeActivityLockView(snapshot: context.state)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: RecognizeActivityText.icon(context.state))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(WidgetMetrics.accentRed)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    // 展开态中间已经是「正在识别 0:12」（原生走秒）；右上再放倒计时会被挤成「0:…」，
                    // listening 留空，其余阶段仍显示短状态（辨认中/没听出/失败/歌名）。
                    if context.state.phase != .listening {
                        Text(RecognizeActivityText.compact(context.state))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    RecognizeActivityStatusText(snapshot: context.state)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RecognizeActivityExpandedBottom(snapshot: context.state)
                }
            } compactLeading: {
                Image(systemName: RecognizeActivityText.icon(context.state))
                    .foregroundStyle(WidgetMetrics.accentRed)
                    .widgetURL(AppLinkPolicy.url(for: .recognize))
            } compactTrailing: {
                if let timer = RecognizeActivityTimer.countdownText(context.state) {
                    timer
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .widgetURL(AppLinkPolicy.url(for: .recognize))
                } else {
                    Text(RecognizeActivityText.compact(context.state))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .widgetURL(AppLinkPolicy.url(for: .recognize))
                }
            } minimal: {
                Image(systemName: RecognizeActivityText.icon(context.state))
                    .foregroundStyle(WidgetMetrics.accentRed)
                    .widgetURL(AppLinkPolicy.url(for: .recognize))
            }
        }
    }
}

// MARK: - 锁屏快捷入口小组件（T107；点开进识曲页，不自动开始，不新增 AppIntent）

private struct RecognizeShortcutEntry: TimelineEntry {
    let date: Date
}

private struct RecognizeShortcutProvider: TimelineProvider {
    func placeholder(in context: Context) -> RecognizeShortcutEntry {
        RecognizeShortcutEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (RecognizeShortcutEntry) -> Void) {
        completion(RecognizeShortcutEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RecognizeShortcutEntry>) -> Void) {
        let entry = RecognizeShortcutEntry(date: Date())
        completion(Timeline(entries: [entry], policy: .never))
    }
}

private struct RecognizeShortcutWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryCircular {
                Image(systemName: "mic.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .accessibilityHidden(true)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(RecognizeCopy.shortcutWidgetTitle)
                            .font(.headline)
                            .lineLimit(1)
                        Text(RecognizeCopy.shortcutWidgetSubtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(AppLinkPolicy.url(for: .recognize))
    }
}

struct RecognizeLockScreenWidget: Widget {
    private let kind = "JZRecognizeLockWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RecognizeShortcutProvider()) { _ in
            RecognizeShortcutWidgetView()
        }
        .configurationDisplayName("听歌识曲")
        .description("锁屏点开直接到识曲页。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

@main
struct JZWidgetsBundle: WidgetBundle {
    var body: some Widget {
        JZMusicWidget()
        RecognizeLiveActivityWidget()
        RecognizeLockScreenWidget()
    }
}
