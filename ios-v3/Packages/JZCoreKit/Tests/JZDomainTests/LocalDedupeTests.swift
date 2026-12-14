import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private func dedupeTrack(_ raw: String, title: String = "晴天", artists: [String] = ["周杰伦"],
                         album: String = "叶惠美", duration: TimeInterval = 240) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: "qq", raw: raw),
                   title: title, artists: artists, album: album,
                   duration: duration, coverURL: nil, platform: .qq)
}

private func dedupeRecord(_ track: DisplayedTrack) -> DownloadItem {
    DownloadItem(track: track, requestedQuality: .high)
}

final class LocalDedupeTests: XCTestCase {
    func testSameTitleArtistAndDurationIsDuplicate() async {
        let record = dedupeRecord(dedupeTrack("online-1"))
        let duplicate = await LocalDedupe().duplicateID(for: dedupeTrack("local-1"), in: [record])

        XCTAssertEqual(duplicate, record.id)
    }

    func testDifferentArtistIsNotDuplicate() async {
        let record = dedupeRecord(dedupeTrack("online-1", artists: ["周杰伦"], album: "叶惠美"))
        let duplicate = await LocalDedupe().duplicateID(
            for: dedupeTrack("local-1", artists: ["林俊杰"], album: "范特西"), in: [record])

        XCTAssertNil(duplicate)
    }

    func testDifferentVersionClassIsNotDuplicate() async {
        let dedupe = LocalDedupe()
        let studio = dedupeRecord(dedupeTrack("online-1", title: "晴天"))
        let live = dedupeRecord(dedupeTrack("online-2", title: "晴天 (Live)"))
        let remix = dedupeRecord(dedupeTrack("online-3", title: "晴天 (Remix)"))

        let fileIsLive = await dedupe.duplicateID(
            for: dedupeTrack("local-1", title: "晴天 (Live)"), in: [studio])
        XCTAssertNil(fileIsLive)

        let fileIsStudio = await dedupe.duplicateID(
            for: dedupeTrack("local-2", title: "晴天"), in: [live])
        XCTAssertNil(fileIsStudio)

        let fileIsRemix = await dedupe.duplicateID(
            for: dedupeTrack("local-3", title: "晴天 (Remix)"), in: [studio])
        XCTAssertNil(fileIsRemix)

        let sameLive = await dedupe.duplicateID(
            for: dedupeTrack("local-4", title: "晴天 (Live)"), in: [live])
        XCTAssertEqual(sameLive, live.id)

        let sameRemix = await dedupe.duplicateID(
            for: dedupeTrack("local-5", title: "晴天 (Remix)"), in: [remix])
        XCTAssertEqual(sameRemix, remix.id)
    }

    func testDurationBeyondToleranceIsNotDuplicate() async {
        let record = dedupeRecord(dedupeTrack("online-1", duration: 240))
        let beyond = 240 + DurationTolerance.sameRecording + 1
        let far = await LocalDedupe().duplicateID(
            for: dedupeTrack("local-1", duration: beyond), in: [record])
        XCTAssertNil(far)

        let within = 240 + DurationTolerance.sameRecording
        let near = await LocalDedupe().duplicateID(
            for: dedupeTrack("local-2", duration: within), in: [record])
        XCTAssertEqual(near, record.id)
    }

    func testUnknownDurationIsTolerated() async {
        let record = dedupeRecord(dedupeTrack("online-1", duration: 0))
        let duplicate = await LocalDedupe().duplicateID(
            for: dedupeTrack("local-1", duration: 240), in: [record])

        XCTAssertEqual(duplicate, record.id)
    }

    func testDifferentTitleIsNotDuplicate() async {
        let record = dedupeRecord(dedupeTrack("online-1", title: "稻香", album: "叶惠美"))
        let duplicate = await LocalDedupe().duplicateID(
            for: dedupeTrack("local-1", title: "晴天", album: "范特西"), in: [record])

        XCTAssertNil(duplicate)
    }

    func testOverlappingArtistIsDuplicate() async {
        let record = dedupeRecord(dedupeTrack("online-1", artists: ["周杰伦", "费玉清"]))
        let duplicate = await LocalDedupe().duplicateID(
            for: dedupeTrack("local-1", artists: ["周杰伦"]), in: [record])

        XCTAssertEqual(duplicate, record.id)
    }

    func testNoRecordsMeansNoDuplicate() async {
        let duplicate = await LocalDedupe().duplicateID(for: dedupeTrack("local-1"), in: [])
        XCTAssertNil(duplicate)
    }

    func testReturnsFirstMatchingRecord() async {
        let different = dedupeRecord(dedupeTrack("online-1", title: "稻香", album: "范特西"))
        let firstMatch = dedupeRecord(dedupeTrack("online-2"))
        let secondMatch = dedupeRecord(dedupeTrack("online-3"))

        let duplicate = await LocalDedupe().duplicateID(
            for: dedupeTrack("local-1"), in: [different, firstMatch, secondMatch])

        XCTAssertEqual(duplicate, firstMatch.id)
    }
}
