import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private func alignmentTrack(title: String = "晴天", artists: [String] = ["周杰伦"],
                            album: String = "叶惠美", duration: TimeInterval = 240,
                            coverURL: String? = nil) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: "local", raw: "file-1"),
                   title: title, artists: artists, album: album,
                   duration: duration, coverURL: coverURL, platform: .local)
}

private func alignmentStates(_ report: AlignmentReport) -> [MetadataField: LocalLibraryPolicies.Alignment.State] {
    Dictionary(uniqueKeysWithValues: report.rows.map { ($0.field, $0.state) })
}

final class AlignmentCheckerTests: XCTestCase {
    func testRowsFollowPolicyFieldOrder() {
        let track = alignmentTrack()
        let report = AlignmentChecker.report(track: track, facts: LocalFileFacts(),
                                             hasCoverSidecar: false)

        XCTAssertEqual(report.rows.map(\.field), LocalLibraryPolicies.Alignment.fields)
        XCTAssertEqual(report.trackID, track.id)
        XCTAssertFalse(report.fileUnreadable)
    }

    func testMatchedFieldsAreEqual() {
        let track = alignmentTrack(coverURL: "https://cdn.example.com/cover.jpg")
        let facts = LocalFileFacts(title: "晴天", artist: "周杰伦", album: "叶惠美",
                                   lyrics: nil, duration: 240, hasCover: true)
        let report = AlignmentChecker.report(track: track, facts: facts, hasCoverSidecar: false)
        let states = alignmentStates(report)

        XCTAssertEqual(states[.title], .equal)
        XCTAssertEqual(states[.artist], .equal)
        XCTAssertEqual(states[.album], .equal)
        XCTAssertEqual(states[.cover], .equal)
        XCTAssertEqual(states[.lyrics], .empty)
        XCTAssertEqual(states[.duration], .equal)
        XCTAssertTrue(report.mismatchedFields.isEmpty)

        let rows = Dictionary(uniqueKeysWithValues: report.rows.map { ($0.field, $0) })
        XCTAssertEqual(rows[.title]?.recordValue, "晴天")
        XCTAssertEqual(rows[.title]?.fileValue, "晴天")
        XCTAssertEqual(rows[.artist]?.recordValue, "周杰伦")
        XCTAssertEqual(rows[.duration]?.recordValue, "240")
        XCTAssertEqual(rows[.duration]?.fileValue, "240")
    }

    func testMixedStatesAreJudgedPerField() {
        let track = alignmentTrack(artists: ["周杰伦", "费玉清"], duration: 240, coverURL: nil)
        let facts = LocalFileFacts(title: "晴天", artist: "周杰伦", album: nil,
                                   lyrics: "第一行歌词", duration: 250, hasCover: false)
        let report = AlignmentChecker.report(track: track, facts: facts, hasCoverSidecar: false)
        let states = alignmentStates(report)

        XCTAssertEqual(states[.title], .equal)
        XCTAssertEqual(states[.artist], .different)
        XCTAssertEqual(states[.album], .missing)
        XCTAssertEqual(states[.cover], .empty)
        XCTAssertEqual(states[.lyrics], .different)
        XCTAssertEqual(states[.duration], .different)
        XCTAssertTrue(report.hasDifference)
        XCTAssertEqual(Set(report.mismatchedFields), Set([.artist, .album, .lyrics, .duration]))
    }

    func testBothSidesEmptyMeansEmptyState() {
        let track = alignmentTrack(title: "", artists: [], album: "", duration: 0)
        let report = AlignmentChecker.report(track: track, facts: LocalFileFacts(),
                                             hasCoverSidecar: false)

        XCTAssertTrue(report.rows.allSatisfy { $0.state == .empty })
        XCTAssertTrue(report.mismatchedFields.isEmpty)
        XCTAssertFalse(report.fileUnreadable)
    }

    func testNilFactsMarksEveryRowMissing() {
        let track = alignmentTrack(coverURL: "https://cdn.example.com/cover.jpg")
        let report = AlignmentChecker.report(track: track, facts: nil, hasCoverSidecar: true)

        XCTAssertTrue(report.fileUnreadable)
        XCTAssertTrue(report.rows.allSatisfy { $0.state == .missing })
        XCTAssertTrue(report.rows.allSatisfy { $0.fileValue == nil })
        XCTAssertEqual(report.rows.first { $0.field == .title }?.recordValue, "晴天")
        XCTAssertEqual(report.rows.first { $0.field == .cover }?.recordValue, "has")
    }

    func testUnreadableFactsIsMissingNotEqual() {
        let track = alignmentTrack()
        let facts = LocalFileFacts(title: "晴天", artist: "周杰伦", album: "叶惠美",
                                   lyrics: nil, duration: 240, hasCover: false,
                                   unreadable: true)
        let report = AlignmentChecker.report(track: track, facts: facts, hasCoverSidecar: false)

        XCTAssertTrue(report.fileUnreadable)
        XCTAssertTrue(report.rows.allSatisfy { $0.state == .missing })
        XCTAssertTrue(report.rows.allSatisfy { $0.fileValue == nil })
    }

    func testCoverRecordValueUsesCoverURLOrSidecar() {
        let factsWithCover = LocalFileFacts(hasCover: true)
        let withoutSource = AlignmentChecker.report(track: alignmentTrack(coverURL: nil),
                                                    facts: factsWithCover, hasCoverSidecar: false)
        XCTAssertEqual(alignmentStates(withoutSource)[.cover], .different)

        let sidecar = AlignmentChecker.report(track: alignmentTrack(coverURL: nil),
                                              facts: factsWithCover, hasCoverSidecar: true)
        XCTAssertEqual(alignmentStates(sidecar)[.cover], .equal)

        let remote = AlignmentChecker.report(track: alignmentTrack(coverURL: "https://x/1.jpg"),
                                             facts: factsWithCover, hasCoverSidecar: false)
        XCTAssertEqual(alignmentStates(remote)[.cover], .equal)

        let fileWithoutCover = AlignmentChecker.report(track: alignmentTrack(coverURL: "https://x/1.jpg"),
                                                       facts: LocalFileFacts(), hasCoverSidecar: false)
        XCTAssertEqual(alignmentStates(fileWithoutCover)[.cover], .missing)
    }

    func testDurationComparesWholeSeconds() {
        let track = alignmentTrack(duration: 240.7)
        let report = AlignmentChecker.report(track: track, facts: LocalFileFacts(duration: 240),
                                             hasCoverSidecar: false)

        XCTAssertEqual(alignmentStates(report)[.duration], .equal)
    }

    func testAdoptingFileTruthOverwritesNonEmptyFields() {
        let track = alignmentTrack(title: "旧歌名", artists: ["旧歌手"], album: "旧专辑",
                                   duration: 200, coverURL: "https://x/old.jpg")
        let facts = LocalFileFacts(title: "新歌名", artist: "新歌手A/新歌手B", album: "新专辑",
                                   duration: 210, hasCover: true)
        let adopted = AlignmentChecker.trackAdoptingFileTruth(track, facts: facts)

        XCTAssertEqual(adopted.title, "新歌名")
        XCTAssertEqual(adopted.artists, ["新歌手A", "新歌手B"])
        XCTAssertEqual(adopted.album, "新专辑")
        XCTAssertEqual(adopted.id, track.id)
        XCTAssertEqual(adopted.platform, track.platform)
        XCTAssertEqual(adopted.duration, track.duration)
        XCTAssertEqual(adopted.coverURL, track.coverURL)
    }

    func testAdoptingFileTruthKeepsRecordWhenFileFieldEmpty() {
        let track = alignmentTrack()
        let facts = LocalFileFacts(title: nil, artist: "   ", album: "")
        let adopted = AlignmentChecker.trackAdoptingFileTruth(track, facts: facts)

        XCTAssertEqual(adopted.title, track.title)
        XCTAssertEqual(adopted.artists, track.artists)
        XCTAssertEqual(adopted.album, track.album)
    }

    func testAdoptingUnreadableFactsReturnsTrackUnchanged() {
        let track = alignmentTrack()
        let facts = LocalFileFacts(title: "别的歌", unreadable: true)

        XCTAssertEqual(AlignmentChecker.trackAdoptingFileTruth(track, facts: facts), track)
    }
}
