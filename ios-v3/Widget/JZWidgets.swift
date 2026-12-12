import SwiftUI
import WidgetKit

private struct JZWidgetEntry: TimelineEntry {
    let date: Date
}

private struct JZWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> JZWidgetEntry {
        JZWidgetEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (JZWidgetEntry) -> Void) {
        completion(JZWidgetEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<JZWidgetEntry>) -> Void) {
        completion(Timeline(entries: [JZWidgetEntry(date: Date())], policy: .never))
    }
}

private struct JZWidgetView: View {
    let entry: JZWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("JZ 音乐")
                .font(.headline)
            Text("M0 骨架")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct JZMusicWidget: Widget {
    private let kind = "JZMusicWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: JZWidgetProvider()) { entry in
            JZWidgetView(entry: entry)
        }
        .configurationDisplayName("今日精选")
        .description("主屏小部件（M0 骨架）")
        .supportedFamilies([.systemSmall])
    }
}

@main
struct JZWidgetsBundle: WidgetBundle {
    var body: some Widget {
        JZMusicWidget()
    }
}
