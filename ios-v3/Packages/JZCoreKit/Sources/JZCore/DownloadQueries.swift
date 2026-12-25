import Foundation

/// 下载列表的纯查询（搜索 + 歌手筛选 = 并且关系；三组顺序固定；未解决清单）。
public enum DownloadListQuery {
    public static func visible(_ items: [DownloadItem], keyword: String,
                               artist: String?) -> [DownloadItem] {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            matchesKeyword(item.track, keyword: trimmed) && matchesArtist(item.track, artist: artist)
        }
    }

    public static func matchesKeyword(_ track: DisplayedTrack, keyword: String) -> Bool {
        guard !keyword.isEmpty else { return true }
        return containsKeyword(keyword, in: track.title)
            || containsKeyword(keyword, in: track.artistLine)
            || containsKeyword(keyword, in: track.album)
    }

    /// 本页展示过滤的「包含」口径（小写后包含），只此一处。
    public static func containsKeyword(_ keyword: String, in text: String) -> Bool {
        text.lowercased().contains(keyword)
    }

    public static func matchesArtist(_ track: DisplayedTrack, artist: String?) -> Bool {
        guard let artist, !artist.isEmpty else { return true }
        return track.artists.contains(artist) || track.artistLine == artist
    }

    /// 歌手胶囊的曲数：与 `matchesArtist` 同口径（`track.artists` 含该名，或 `artistLine == 该名`）。
    /// 一次遍历建字典，避免每个胶囊各自 filter 整列（887 首 × 数百歌手会反复扫描）。
    public static func artistCounts(_ items: [DownloadItem]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for item in items {
            var keys = Set(item.track.artists)
            let line = item.track.artistLine
            if !line.isEmpty { keys.insert(line) }
            for key in keys where !key.isEmpty {
                counts[key, default: 0] += 1
            }
        }
        return counts
    }

    /// 下载页歌手筛选项：全部出现过的歌手（去重后按拼音/字典序）。
    /// 歌手筛选弹层的搜索口径（M8-10 T12）：与全局模糊匹配同一引擎（子串/前缀/子序列/别名），
    /// 忽略大小写/繁简/空格；空查询返回原列。
    public static func filterArtists(_ names: [String], query: String) -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return names }
        return names.filter {
            ArtistSearchRules.matchScore(name: $0, alias: nil, query: trimmed) != nil
        }
    }

    public static func artists(_ items: [DownloadItem]) -> [String] {
        var seen = Set<String>()
        var names: [String] = []
        for item in items {
            let values = item.track.artists.isEmpty ? [item.track.artistLine] : item.track.artists
            for name in values where !name.isEmpty && seen.insert(name).inserted {
                names.append(name)
            }
        }
        return names.sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    /// 三组：进行中 → 已完成 → 失败；空组不出现；取消的不出现。
    public static func groups(_ items: [DownloadItem]) -> [(group: DownloadGroup, items: [DownloadItem])] {
        let sorted = sortedAll(items)
        return DownloadGroup.allCases.compactMap { group in
            let members = sorted.filter { $0.group == group }
            return members.isEmpty ? nil : (group, members)
        }
    }

    public static func sortedAll(_ items: [DownloadItem]) -> [DownloadItem] {
        items
            .filter { $0.group != nil }
            .enumerated()
            .sorted { lhs, rhs in
                let left = sortBucket(lhs.element)
                let right = sortBucket(rhs.element)
                if left != right { return left < right }
                if lhs.element.createdAt != rhs.element.createdAt {
                    return lhs.element.createdAt > rhs.element.createdAt
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private static func sortBucket(_ item: DownloadItem) -> Int {
        switch item.status {
        case .downloading: return 0
        case .verifying: return 1
        case .awaitingConfirmation: return 2
        case .resolving: return 3
        case .queued: return 4
        case .failed: return 5
        case .completed: return 6
        case .cancelled: return 7
        }
    }

    /// 已完成条目的总体积（头图「共 X 首 · Y MB」用）。
    public static func completedBytes(_ items: [DownloadItem]) -> Int64 {
        items.filter { $0.status == .completed }.reduce(0) { $0 + $1.progress.receivedBytes }
    }

    public static func completedCount(_ items: [DownloadItem]) -> Int {
        items.filter { $0.status == .completed }.count
    }

    /// 已完成条目的总时长（秒；与 `completedCount`/`completedBytes` 同一「已完成」筛选）。
    public static func completedSeconds(_ items: [DownloadItem]) -> Int {
        items.filter { $0.status == .completed }
            .reduce(0) { $0 + max(0, Int($1.track.duration.rounded())) }
    }

    /// 头图摘要的时长文案（旧版同款：≥1 小时写「X 小时 Y 分」，否则「N 分钟」；0 秒返回空串）。
    public static func durationText(_ seconds: Int) -> String {
        guard seconds > 0 else { return "" }
        let hours = seconds / DownloadPolicies.secondsPerHour
        let minutes = (seconds % DownloadPolicies.secondsPerHour) / DownloadPolicies.secondsPerMinute
        if hours > 0 {
            return minutes > 0 ? "\(hours) 小时 \(minutes) 分" : "\(hours) 小时"
        }
        return "\(max(1, minutes)) 分钟"
    }

    /// 未解决 = 失败 + 已完成但文件丢失（FR-DL-014）。
    public static func unresolved(_ items: [DownloadItem]) -> [DownloadItem] {
        items.filter { $0.status == .failed || $0.needsRedownload }
    }

    /// 整段复制的文案：一行一首，带失败原因。
    public static func unresolvedText(_ items: [DownloadItem]) -> String {
        unresolved(items).map { item in
            var line = "\(item.track.artistLine) - \(item.track.title)"
            if let failure = item.failure {
                line += "（\(FailureCopy.message(for: failure))）"
            } else if item.needsRedownload {
                line += "（\(FailureCopy.downloadFileMissing)）"
            }
            return line
        }
        .joined(separator: "\n")
    }
}

/// 体积文案只有这一份（视图不再自己除 1024）。
public enum ByteText {
    public static func megabytes(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes)) / Double(DownloadPolicies.bytesPerMegabyte)
        if value >= DownloadPolicies.tenMegabytes {
            return String(format: "%.0f MB", value)
        }
        return String(format: "%.1f MB", value)
    }
}
