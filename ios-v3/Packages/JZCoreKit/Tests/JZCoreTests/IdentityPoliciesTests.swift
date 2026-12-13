import XCTest
@testable import JZCore

final class IdentityPoliciesTests: XCTestCase {
    func testSearchDedupeKeyBuildsTitleArtistAndVersionString() {
        XCTAssertEqual(
            SearchDedupePolicy.key(title: "晴天", artists: ["周杰伦"], versionClass: .studio),
            "晴天|周杰伦|studio"
        )
        XCTAssertEqual(
            SearchDedupePolicy.key(title: "晴天 (Live)", artists: ["周杰伦"], versionClass: .live),
            "晴天(live)|周杰伦|live"
        )
    }

    func testSearchDedupeKeyDoesNotStripBrackets() {
        let plain = SearchDedupePolicy.key(title: "晴天", artists: ["周杰伦"], versionClass: .live)
        let live = SearchDedupePolicy.key(title: "晴天 (Live)", artists: ["周杰伦"], versionClass: .live)
        XCTAssertNotEqual(plain, live)
        XCTAssertEqual(plain, "晴天|周杰伦|live")
    }

    func testSearchDedupeKeyIgnoresArtistOrder() {
        let forward = SearchDedupePolicy.key(
            title: "晴天", artists: ["周杰伦", "费玉清"], versionClass: .studio
        )
        let reversed = SearchDedupePolicy.key(
            title: "晴天", artists: ["费玉清", "周杰伦"], versionClass: .studio
        )
        XCTAssertEqual(forward, reversed)
        XCTAssertEqual(forward, "晴天|周杰伦&费玉清|studio")
    }

    func testSearchDedupeKeyFoldsTraditionalAndCase() {
        let mixed = SearchDedupePolicy.key(
            title: "HELLO", artists: ["周杰倫"], versionClass: .studio
        )
        XCTAssertEqual(mixed, "hello|周杰伦|studio")
        XCTAssertEqual(
            mixed,
            SearchDedupePolicy.key(title: "hello", artists: ["周杰伦"], versionClass: .studio)
        )
    }

    func testSearchDedupeKeyIncludesVersionClass() {
        let studio = SearchDedupePolicy.key(title: "晴天", artists: ["周杰伦"], versionClass: .studio)
        let live = SearchDedupePolicy.key(title: "晴天", artists: ["周杰伦"], versionClass: .live)
        XCTAssertNotEqual(studio, live)
        XCTAssertTrue(studio.hasSuffix("|studio"))
        XCTAssertTrue(live.hasSuffix("|live"))
    }

    func testMetadataScoreIsOneForIdenticalMetadata() {
        let ref = RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美", duration: 200)
        XCTAssertEqual(MetadataMatchPolicy.score(candidate: ref, against: ref), 1.0, accuracy: 1e-9)
    }

    func testMetadataScoreStaysInsideTheUnitInterval() {
        let expected = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 200)
        let unrelated = RecordingRef(title: "稻香", artists: ["周杰伦"], duration: 205)
        let noDuration = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let scores = [
            MetadataMatchPolicy.score(candidate: unrelated, against: expected),
            MetadataMatchPolicy.score(candidate: noDuration, against: expected),
        ]
        for score in scores {
            XCTAssertGreaterThanOrEqual(score, 0)
            XCTAssertLessThanOrEqual(score, 1)
        }
        XCTAssertEqual(scores[0], 0.3, accuracy: 1e-9)
        XCTAssertEqual(scores[1], 0.9, accuracy: 1e-9)
    }

    func testMetadataScoreDropsClearlyWhenSingersDiffer() {
        let expected = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 200)
        let disjoint = RecordingRef(title: "晴天", artists: ["林俊杰"], duration: 200)
        let overlapping = RecordingRef(title: "晴天", artists: ["周杰伦", "费玉清"], duration: 200)
        XCTAssertEqual(
            MetadataMatchPolicy.score(candidate: disjoint, against: expected), 0.7, accuracy: 1e-9
        )
        XCTAssertEqual(
            MetadataMatchPolicy.score(candidate: overlapping, against: expected), 0.88, accuracy: 1e-9
        )
    }

    func testMetadataScoreWithoutDurationsUsesTitleAndSingerOnly() {
        let expected = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let candidate = RecordingRef(title: "晴天", artists: ["周杰伦"])
        XCTAssertEqual(
            MetadataMatchPolicy.score(candidate: candidate, against: expected), 0.9, accuracy: 1e-9
        )
    }

    func testMetadataScoreTreatsEmptyArtistAsNoSingerEvidence() {
        let expected = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 200)
        let candidate = RecordingRef(title: "晴天", artists: [], duration: 200)
        XCTAssertEqual(
            MetadataMatchPolicy.score(candidate: candidate, against: expected), 0.7, accuracy: 1e-9
        )
    }

    func testRecognizeGroupingKeyGroupsDifferentVersionsOfSameSong() {
        let studio = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let live = RecordingRef(title: "晴天 (Live)", artists: ["周杰伦"])
        XCTAssertEqual(RecognizeGroupingPolicy.recordingKey(studio), "晴天|周杰伦")
        XCTAssertEqual(RecognizeGroupingPolicy.recordingKey(studio), RecognizeGroupingPolicy.recordingKey(live))
    }

    func testRecognizeGroupingKeySeparatesDifferentSongsAndSingers() {
        let songA = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let songB = RecordingRef(title: "稻香", artists: ["周杰伦"])
        let otherSinger = RecordingRef(title: "晴天", artists: ["林俊杰"])
        XCTAssertNotEqual(RecognizeGroupingPolicy.recordingKey(songA), RecognizeGroupingPolicy.recordingKey(songB))
        XCTAssertNotEqual(RecognizeGroupingPolicy.recordingKey(songA), RecognizeGroupingPolicy.recordingKey(otherSinger))
    }

    func testRecognizeGroupingKeyIgnoresArtistOrder() {
        let forward = RecordingRef(title: "晴天", artists: ["周杰伦", "费玉清"])
        let reversed = RecordingRef(title: "晴天", artists: ["费玉清", "周杰伦"])
        XCTAssertEqual(RecognizeGroupingPolicy.recordingKey(forward), "晴天|周杰伦&费玉清")
        XCTAssertEqual(RecognizeGroupingPolicy.recordingKey(forward), RecognizeGroupingPolicy.recordingKey(reversed))
    }

    func testRecognizeGroupingKeyFoldsTraditionalTitle() {
        let traditional = RecordingRef(title: "愛", artists: ["周杰伦"])
        let simplified = RecordingRef(title: "爱", artists: ["周杰伦"])
        XCTAssertEqual(RecognizeGroupingPolicy.recordingKey(traditional), "爱|周杰伦")
        XCTAssertEqual(RecognizeGroupingPolicy.recordingKey(traditional), RecognizeGroupingPolicy.recordingKey(simplified))
    }

    func testLyricsScoreRewardsCandidatesPassingTheIdentityGate() {
        let expected = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 200)
        let passing = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 201)
        let failing = RecordingRef(title: "稻香", artists: ["林俊杰"], duration: 300)
        let passingScore = LyricsCandidateScore.score(
            claimed: passing, expected: expected, wordLevel: false, lineCount: 10
        )
        let failingScore = LyricsCandidateScore.score(
            claimed: failing, expected: expected, wordLevel: false, lineCount: 10
        )
        XCTAssertEqual(passingScore, 140)
        XCTAssertEqual(failingScore, 10)
        XCTAssertGreaterThan(passingScore, failingScore)
    }

    func testLyricsScoreIsZeroWithoutClaimedIdentity() {
        let expected = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 200)
        XCTAssertEqual(
            LyricsCandidateScore.score(claimed: nil, expected: expected, wordLevel: true, lineCount: 10), 0
        )
    }

    func testLyricsScoreCountsWordLevelAndCapsLineCountAtHundred() {
        let expected = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 200)
        let failing = RecordingRef(title: "稻香", artists: ["林俊杰"], duration: 300)
        XCTAssertEqual(
            LyricsCandidateScore.score(claimed: failing, expected: expected, wordLevel: true, lineCount: 500), 120
        )
        XCTAssertEqual(
            LyricsCandidateScore.score(claimed: failing, expected: expected, wordLevel: true, lineCount: 100), 120
        )
    }

    func testDiscoverMergeKeyIsEqualForSameSongOnDifferentPlatforms() {
        let fromNetease = RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美", duration: 200)
        let fromQQ = RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美", duration: 201)
        XCTAssertEqual(DiscoverMergePolicy.key(fromNetease), "晴天|周杰伦")
        XCTAssertEqual(DiscoverMergePolicy.key(fromNetease), DiscoverMergePolicy.key(fromQQ))
    }

    func testDiscoverMergeKeySeparatesDifferentArtists() {
        let original = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let otherSinger = RecordingRef(title: "晴天", artists: ["林俊杰"])
        XCTAssertNotEqual(DiscoverMergePolicy.key(original), DiscoverMergePolicy.key(otherSinger))
    }

    func testDiscoverMergeKeyFoldsTraditionalAndIgnoresArtistOrder() {
        let mixed = RecordingRef(title: "愛", artists: ["費玉清", "周杰倫"])
        let plain = RecordingRef(title: "爱", artists: ["周杰伦", "费玉清"])
        XCTAssertEqual(DiscoverMergePolicy.key(mixed), "爱|周杰伦&费玉清")
        XCTAssertEqual(DiscoverMergePolicy.key(mixed), DiscoverMergePolicy.key(plain))
    }
}
