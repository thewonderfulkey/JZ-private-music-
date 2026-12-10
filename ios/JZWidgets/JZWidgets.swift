import SwiftUI
import WidgetKit











struct DailyPicksEntry: TimelineEntry {
    let date: Date
    let category: String
    let songs: [String]
}

struct DailyPicksProvider: TimelineProvider {

    func placeholder(in context: Context) -> DailyPicksEntry {
        DailyPicksEntry(date: Date(), category: "华语经典", songs: ["晴天", "七里香", "青花瓷"])
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyPicksEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyPicksEntry>) -> Void) {
        let entry = currentEntry()

        let tomorrow = Calendar.current.startOfDay(for: entry.date.addingTimeInterval(86_400))
        completion(Timeline(entries: [entry], policy: .after(tomorrow)))
    }

    private func currentEntry() -> DailyPicksEntry {
        let day = Int(Date().timeIntervalSince1970 / 86_400)
        let playlists = DiscoverCatalog.playlists
        guard !playlists.isEmpty else {
            return DailyPicksEntry(date: Date(), category: "今日精选", songs: [])
        }
        let playlist = playlists[day % playlists.count]
        let picked = DiscoverRules.rotate(playlist.seeds, day: day, take: 3)
        return DailyPicksEntry(date: Date(), category: playlist.title, songs: picked.map { $0.name })
    }
}

struct DailyPicksView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DailyPicksEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Color(.sRGB, red: 0.69, green: 0.23, blue: 0.18))
                    .frame(width: 8, height: 8)
                Text("今日精选 · \(entry.category)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            ForEach(entry.songs.prefix(family == .systemSmall ? 3 : 4), id: \.self) { name in
                Text(name)
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct DailyPicksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JZDailyPicks", provider: DailyPicksProvider()) { entry in
            DailyPicksView(entry: entry)
        }
        .configurationDisplayName("今日精选")
        .description("每天换一批三首歌，点开会进 JZ 音乐。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct JZWidgetsBundle: WidgetBundle {
    var body: some Widget {


        DailyPicksWidget()
    }
}
