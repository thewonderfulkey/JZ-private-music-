import Foundation






enum BannerRules {


    static let autoAdvanceSec: Double = 4








    static let maxPixel: Int = 1400


    static func shouldShow(count: Int) -> Bool { count > 0 }


    static func shouldAutoAdvance(count: Int) -> Bool { count > 1 }


    static func nextIndex(current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let i = current % count
        return i < 0 ? i + count : i
    }


    static func advanced(from current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return nextIndex(current: current + 1, count: count)
    }



    static func usable(_ items: [NeteaseBannerItem]) -> [NeteaseBannerItem] {
        items.filter { !$0.image.isEmpty && $0.playlistID != nil }
    }






    static func caption(_ raw: String) -> String? {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let generic: Set<String> = ["歌单", "演出", "独家策划", "新歌", "数字专辑", "专题", "活动"]
        if generic.contains(title) { return nil }

        if title.count <= 2 { return nil }
        return title
    }
}
