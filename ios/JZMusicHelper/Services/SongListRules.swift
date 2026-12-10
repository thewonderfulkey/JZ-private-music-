import Foundation















enum SongListRules {


    static func showsChrome(totalCount: Int) -> Bool {
        totalCount > 0
    }


    static func noMatch(totalCount: Int, shownCount: Int, query: String) -> Bool {
        guard totalCount > 0, shownCount == 0 else { return false }
        return !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }


    static func trulyEmpty(totalCount: Int) -> Bool {
        totalCount == 0
    }
}
