import Foundation





enum LayoutRules {


    static let maxContentWidth: Double = 700





    static func contentWidth(available: Double, max: Double = maxContentWidth) -> Double {
        guard available.isFinite, available > 0 else { return max }
        return min(available, max)
    }


    static func isWide(_ available: Double) -> Bool {
        available.isFinite && available >= 768
    }












    static func playerWidth(available: Double, screen: Double) -> Double {
        let cap = (screen.isFinite && screen > 0) ? min(screen, maxContentWidth) : maxContentWidth
        guard available.isFinite, available > 0 else { return cap }
        return min(available, cap)
    }







    static func playerGap(availableHeight: Double) -> Double {
        guard availableHeight.isFinite, availableHeight > 0 else { return 16 }
        return min(max(availableHeight * 0.02, 12), 24)
    }








    static func playerCoverSide(width: Double, height: Double) -> Double {
        let w = (width.isFinite && width > 0) ? width : 393
        let h = (height.isFinite && height > 0) ? height : 852
        let byWidth = w - 56
        let byHeight = (h - chromeHeight) * 0.72
        return max(140, min(min(byWidth, byHeight), 380))
    }


    static let chromeHeight: Double = 380
}






enum MiniPlayerMetrics {





    static let barHeight: Double = 56 + 4 + 4


    static let idleBottomInset: Double = 24


    static func listBottomInset(playing: Bool) -> Double {
        playing ? barHeight : idleBottomInset
    }












    static let barCardTop: Double = 56


    static func batchBarBottomInset(playing: Bool) -> Double {
        playing ? barCardTop : 0
    }



    static let batchBarHeight: Double = 52
}





enum LyricsUXRules {





    static let dwellSeconds: Double = 4



    static let tapMaxMovement: Double = 8


    static let tapMaxDuration: Double = 0.5



    static let tapCooldownAfterScroll: Double = 0.35


    static func isTap(moved: Double, duration: Double) -> Bool {
        guard moved.isFinite, duration.isFinite else { return false }
        return abs(moved) <= tapMaxMovement && duration >= 0 && duration <= tapMaxDuration
    }


    static func shouldResumeFollowing(secondsSinceInteraction: Double) -> Bool {
        guard secondsSinceInteraction.isFinite else { return true }
        return secondsSinceInteraction >= dwellSeconds
    }


    static func isTapCoolingDown(secondsSinceScrollEnd: Double) -> Bool {
        guard secondsSinceScrollEnd.isFinite else { return false }
        return secondsSinceScrollEnd < tapCooldownAfterScroll
    }


    static let retryDelaySeconds: Double = 1.5


    static let retryAttempts = 1








    static let scrollLeadMs: Int = 0






    static let seekLandToleranceMs: Int = 1200












    static let seekOptimisticMaxSeconds: Double = 8.0



    enum SeekClockSource: Equatable {

        case usePosition

        case useTarget
    }





    static func seekClockSource(positionMs: Int, targetMs: Int,
                                optimisticExpired: Bool) -> SeekClockSource {
        if abs(positionMs - targetMs) <= seekLandToleranceMs { return .usePosition }
        return optimisticExpired ? .usePosition : .useTarget
    }







    static let lyricSeekHoldToleranceMs: Int = 2500
}











enum PlayerDismissRules {


    static let minDragDistance: Double = 8


    static let dismissDistance: Double = 56


    static let dismissPredictedDistance: Double = 170


    static func shouldDismiss(translation: Double, predicted: Double) -> Bool {
        guard translation.isFinite, predicted.isFinite else { return false }
        guard translation > 0 else { return false }
        return translation >= dismissDistance || predicted >= dismissPredictedDistance
    }
}














enum LyricOffsetRules {


    static let limitMs: Int = 2000


    static let stepMs: Int = 200

    static func clamp(_ value: Int) -> Int {
        min(max(value, -limitMs), limitMs)
    }


    static func effective(global: Int, perSong: [String: Int], songID: String?) -> Int {
        if let songID, let own = perSong[songID] { return clamp(own) }
        return clamp(global)
    }



    static func adjusted(global: Int, perSong: [String: Int], songID: String?, byMs: Int) -> Int {
        clamp(effective(global: global, perSong: perSong, songID: songID) + byMs)
    }
}








enum LyricsCacheRules {


    static let key = "lyrics_cache_limit"


    static let defaultLimit = 200


    static let minLimit = 50


    static let maxLimit = 1000


    static let step = 50


    static func clamp(_ value: Int) -> Int {
        guard value > 0 else { return defaultLimit }
        return min(max(value, minLimit), maxLimit)
    }
}







enum DownloadPathRules {



    static let defaultFolderName = "Download"


    static let musicSubfolder = "Music"
    static let lyricsSubfolder = "Lyrics"
    static let coverSubfolder = "Cover"


    static var foldersSummary: String {
        "\(musicSubfolder) · \(lyricsSubfolder) · \(coverSubfolder)"
    }


    static var defaultPathText: String {
        "文件 › JZ 音乐 › \(defaultFolderName)"
    }






    static func breadcrumb(path: String, home: String = NSHomeDirectory()) -> String {
        if let range = path.range(of: "/com~apple~CloudDocs") {
            return "iCloud Drive" + suffix(path, from: range.upperBound)
        }
        let documents = home + "/Documents"
        if path == documents { return defaultPathText }
        if documents == home { return defaultPathText }
        if path.hasPrefix(documents + "/") {
            return "文件 › JZ 音乐" + suffix(path, from: path.index(path.startIndex, offsetBy: documents.count))
        }
        if path.hasPrefix(home + "/") {
            return "文件" + suffix(path, from: path.index(path.startIndex, offsetBy: home.count))
        }

        let parts = path.split(separator: "/").map(String.init)
        guard let last = parts.last else { return "文件" }
        if parts.count >= 2 { return "文件 › " + parts[parts.count - 2] + " › " + last }
        return "文件 › " + last
    }





    static func sanitizedFolderName(_ raw: String) -> String? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
        guard !cleaned.isEmpty, cleaned != ".", cleaned != ".." else { return nil }
        return cleaned
    }


    private static func suffix(_ path: String, from index: String.Index) -> String {
        let parts = path[index...].split(separator: "/").map(String.init)
        guard !parts.isEmpty else { return "" }
        return " › " + parts.joined(separator: " › ")
    }
}


































































enum PressTiming {


    static let minVisible: Double = 0.16




    static let washStartWidth: Double = 0.52





    static let washExpand: Double = 0.16




    static let washAlphaIn: Double = 0.10


    static let washAlphaTap: Double = 0.18


    static let tapFade: Double = 0.17


    static var washSettled: Double { washExpand + 0.02 }



    static let rowActionDelay: Double = 0.30


    static let pageCoversRow: Double = 0.12


    static var handoffToPage: Double { rowActionDelay + pageCoversRow }


    static func holdAfterRelease(elapsed: Double, minVisible: Double) -> Double {
        guard elapsed.isFinite, minVisible.isFinite, minVisible > 0 else { return 0 }
        return max(0, minVisible - max(0, elapsed))
    }
}









enum ArtistChooserLayout {


    static let rowHeight: Double = 76


    static let maxVisibleRows = 4


    static let verticalPadding: Double = 16


    static func contentHeight(rows: Int) -> Double {
        let visible = min(max(0, rows), maxVisibleRows)
        return Double(visible) * rowHeight + verticalPadding
    }


    static func scrolls(rows: Int) -> Bool {
        max(0, rows) > maxVisibleRows
    }
}
