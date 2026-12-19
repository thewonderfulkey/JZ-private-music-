import SwiftUI
import WidgetKit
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

@main
struct JZWidgetsBundle: WidgetBundle {
    var body: some Widget {
        JZMusicWidget()
    }
}
