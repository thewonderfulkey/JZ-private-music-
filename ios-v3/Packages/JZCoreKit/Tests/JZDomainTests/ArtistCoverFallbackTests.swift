import XCTest
import JZCore
@testable import JZDomain

/// T120：未收录/无头像歌手的头像兜底（旧版 `ArtistSearchRules.songCover` 口径）。
final class ArtistCoverFallbackTests: XCTestCase {
    private let soloCover = "https://y.gtimg.cn/music/photo_new/T002R300x300M000solo.jpg"
    private let duetCover = "https://img2.kuwo.cn/star/albumcover/120/duet.jpg"
    private let otherCover = "https://y.gtimg.cn/music/photo_new/T002R300x300M000other.jpg"

    private func track(platform: MusicPlatform = .kuwo, id: String = "1",
                       title: String = "星降る海", artists: [String],
                       cover: String? = nil) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: id),
                       title: title, artists: artists, album: "专辑",
                       duration: 240, coverURL: cover, platform: platform)
    }

    func testPrefersSoloRecordThenDuet() {
        let duet = track(id: "duet", artists: ["Aqu3ra", "超かぐや姫！"], cover: duetCover)
        let solo = track(id: "solo", artists: ["超かぐや姫！"], cover: soloCover)
        let other = track(id: "other", artists: ["Aqu3ra", "早見沙織"], cover: otherCover)
        XCTAssertEqual(ArtistSearchRules.songCover(from: [duet, solo, other], artistName: "超かぐや姫！"),
                       soloCover, "单人记录优先于合唱记录")
        XCTAssertEqual(ArtistSearchRules.songCover(from: [duet, other], artistName: "超かぐや姫！"),
                       duetCover, "只有合唱记录时用合唱那张")
        XCTAssertNil(ArtistSearchRules.songCover(from: [other], artistName: "超かぐや姫！"),
                     "一条都没挂他 → nil（退当前歌封面，别贴别人的脸）")
    }

    func testMatchesFoldedNamesAndSplitArtistFields() {
        let track = track(id: "1", artists: ["超かぐや姫！", "周杰倫"], cover: duetCover)
        XCTAssertEqual(ArtistSearchRules.songCover(from: [track], artistName: "周杰伦"), duetCover,
                       "繁简/大小写/标点按唯一 fold 规则比较")
        XCTAssertNil(ArtistSearchRules.songCover(from: [track], artistName: " "),
                     "空歌手名不匹配任何记录")
    }

    func testSkipsRecordsWithoutUsableCover() {
        let noCover = track(id: "1", artists: ["Honoka Takahashi"], cover: nil)
        let badCover = track(id: "2", artists: ["Honoka Takahashi"],
                             cover: "https://img4.kuwo.cn/star/starheads/120/a.jpg")
        let good = track(id: "3", artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"], cover: duetCover)
        XCTAssertEqual(ArtistSearchRules.songCover(from: [noCover], artistName: "Honoka Takahashi"), nil)
        XCTAssertEqual(ArtistSearchRules.songCover(from: [badCover, good], artistName: "Honoka Takahashi"),
                       duetCover, "歌手头像/无效图不当封面，继续找可用记录")
    }

    private struct RecordingSearch: SearchServing {
        let outcome: SearchOutcome
        let recorder: RequestRecorder

        func search(_ request: SearchRequest) async -> SearchOutcome {
            await recorder.record(request)
            return outcome
        }

        func suggest(_ prefix: String) async -> [Suggestion] { [] }
    }

    private actor RequestRecorder {
        private var requests: [SearchRequest] = []
        func record(_ request: SearchRequest) { requests.append(request) }
        func all() -> [SearchRequest] { requests }
    }

    func testLookupUsesSingleSearchEntryWithoutRecordingHistory() async {
        let recorder = RequestRecorder()
        let songs = [track(id: "1", artists: ["周杰伦", "方文山"], cover: duetCover)]
        let outcome = SearchOutcome(request: SearchRequest(text: "方文山"), songs: songs,
                                    platformStatus: [], mergedCount: 1, dedupedCount: 0,
                                    hasMore: false)
        let lookup = ArtistCoverLookup(search: RecordingSearch(outcome: outcome, recorder: recorder))
        let cover = await lookup.coverURL(artistName: " 方文山 ")
        XCTAssertEqual(cover, duetCover, "按歌手名搜到的挂名歌曲封面可用")
        let requests = await recorder.all()
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.trimmedText, "方文山")
        XCTAssertEqual(requests.first?.recordHistory, false, "头像兜底不得写进用户搜索历史")
        XCTAssertEqual(requests.first?.scope, .all)
        XCTAssertEqual(requests.first?.page, 1)
    }

    func testLookupSkipsSearchForBlankName() async {
        let recorder = RequestRecorder()
        let empty = SearchOutcome(request: SearchRequest(text: " "), songs: [], platformStatus: [],
                                  mergedCount: 0, dedupedCount: 0, hasMore: false)
        let lookup = ArtistCoverLookup(search: RecordingSearch(outcome: empty, recorder: recorder))
        let cover = await lookup.coverURL(artistName: "   ")
        XCTAssertNil(cover)
        let count = await recorder.all().count
        XCTAssertEqual(count, 0, "空名字不发搜索请求")
    }

    func testLookupUsesDisplayCoverBackfillWhenTrackCoverMissing() async {
        let recorder = RequestRecorder()
        let song = track(id: "1", artists: ["方文山"], cover: nil)
        let outcome = SearchOutcome(request: SearchRequest(text: "方文山"), songs: [song],
                                    platformStatus: [], mergedCount: 1, dedupedCount: 0,
                                    hasMore: false, alternates: [:],
                                    displayCoverURLs: [song.id: soloCover])
        let lookup = ArtistCoverLookup(search: RecordingSearch(outcome: outcome, recorder: recorder))
        let cover = await lookup.coverURL(artistName: "方文山")
        XCTAssertEqual(cover, soloCover, "同结果集跨源回填的封面也算可用")
    }
}
