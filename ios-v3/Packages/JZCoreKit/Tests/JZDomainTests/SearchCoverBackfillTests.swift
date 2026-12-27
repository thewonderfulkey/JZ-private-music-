import XCTest
import JZCore
@testable import JZDomain

/// T42：搜索结果同结果集内的跨源封面回填（零额外请求；复用 CoverMatch 身份闸）。
final class SearchCoverBackfillTests: XCTestCase {
    private func track(platform: MusicPlatform, id: String, title: String = "晴天",
                       artists: [String] = ["周杰伦"], album: String = "叶惠美",
                       duration: TimeInterval = 269, cover: String? = nil) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: id),
                       title: title, artists: artists, album: album,
                       duration: duration, coverURL: cover, platform: platform)
    }

    private let cover = "https://y.gtimg.cn/music/photo_new/T002R300x300M000000MkMni19ClKG.jpg"

    func testBackfillsMissingCoverFromOtherPlatformSameSong() {
        let kuwo = track(platform: .kuwo, id: "1", cover: nil)
        let qq = track(platform: .qq, id: "q1", cover: cover)
        XCTAssertTrue(SearchCoverBackfill.covers(songs: [kuwo], alternates: [:]).isEmpty,
                      "没有其它平台候选时不回填")
        let map = SearchCoverBackfill.covers(songs: [kuwo], alternates: [kuwo.id: [qq]])
        XCTAssertEqual(map[kuwo.id], cover, "其它平台同曲（标题/歌手/版本/时长均过闸）可回填")
    }

    func testPoolIncludesKeptRowsAndAlternates() {
        let kuwo = track(platform: .kuwo, id: "1")
        let qqKept = track(platform: .qq, id: "q1", cover: cover)
        let map = SearchCoverBackfill.covers(songs: [kuwo, qqKept], alternates: [:])
        XCTAssertEqual(map[kuwo.id], cover, "同一批保留行里的其它平台行也是候选")
        XCTAssertNil(map[qqKept.id], "已有封面的行不进入映射")
    }

    func testDoesNotBackfillFromSamePlatformOrMismatchedIdentity() {
        let kuwo = track(platform: .kuwo, id: "1")
        let samePlatform = track(platform: .kuwo, id: "k2", cover: cover)
        let wrongArtist = track(platform: .qq, id: "q1", artists: ["蔡依林"], cover: cover)
        let live = track(platform: .qq, id: "q2", title: "晴天 (Live)", cover: cover)
        let farDuration = track(platform: .qq, id: "q3", duration: 400, cover: cover)
        let noCover = track(platform: .qq, id: "q4", cover: nil)

        let map = SearchCoverBackfill.covers(
            songs: [kuwo],
            alternates: [kuwo.id: [samePlatform, wrongArtist, live, farDuration, noCover]])
        XCTAssertTrue(map.isEmpty, "同平台/歌手不符/Live 版/时长差 >4s/无封面都不得回填")
    }

    func testDoesNotTouchExistingCoverAndKeepsOriginalTracksUnchanged() {
        let kuwoWithCover = track(platform: .kuwo, id: "1",
                                  cover: "https://img2.kuwo.cn/star/albumcover/120/a.jpg")
        let kuwoMissing = track(platform: .kuwo, id: "2")
        let qq = track(platform: .qq, id: "q1", cover: cover)
        let songs = [kuwoWithCover, kuwoMissing]
        let map = SearchCoverBackfill.covers(
            songs: songs,
            alternates: [kuwoMissing.id: [qq], kuwoWithCover.id: [qq]])
        XCTAssertNil(map[kuwoWithCover.id], "已有封面的行不进入回填映射")
        XCTAssertEqual(map[kuwoMissing.id], cover)
        XCTAssertNil(songs[1].coverURL, "只产出展示映射，不改 DisplayedTrack（记录仍是原始值）")
    }
}
