import Foundation

public enum LegacyLayout {
    public static let favorites = "Documents/favorites.json"
    public static let recentPlays = "Documents/recent_songs.json"
    public static let searchHistory = "Documents/search_history.json"
    public static let searchDates = "Documents/search_dates.json"
    public static let recognizeHistory = "Documents/recognize_history.json"
    public static let importedPlaylists = "Documents/my_playlists.json"
    public static let downloadRecords = "Documents/downloads.json"
    public static let favoriteDates = "Documents/favorite_dates.json"
    public static let favoriteFingerprints = "Documents/favorite_fingerprints.json"
    public static let favoriteAliases = "Documents/favorite_aliases.json"
    public static let favoriteBackfillState = "Documents/favorite_backfill_state.json"

    public static let downloadMusicDir = "Documents/Download/Music"
    public static let companionCoverDir = "Documents/Download/Cover"
    public static let companionLyricsDir = "Documents/Download/Lyrics"
    public static let legacyMusicDir = "Documents/Music"

    public static let playbackCacheDir = "Library/Application Support/PlaybackCache"

    /// 旧版助眠目录（D2 沿用，升级后已下载仍可用；目录名与 `SleepPolicies` 同源）。
    public static let sleepLibraryDir = "Library/Application Support/\(SleepPolicies.downloadFolderName)"
    public static let sleepCacheDir = "Library/Caches/\(SleepPolicies.cacheFolderName)"

    public static let recordPaths = [
        favorites, recentPlays, searchHistory, recognizeHistory, importedPlaylists, downloadRecords,
    ]

    public static let fingerprintPaths = recordPaths + [
        favoriteDates, favoriteFingerprints, favoriteAliases, favoriteBackfillState, searchDates,
    ]

    /// 旧记录的绝对路径 → 相对 Documents 的路径（新版记录与文件端口都按这个基准）。
    public static func containerRelativePath(_ path: String) -> String {
        if let range = path.range(of: "Documents/") {
            return String(path[range.upperBound...])
        }
        return path
    }
}
