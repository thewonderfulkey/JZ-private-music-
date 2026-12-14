import XCTest
@testable import JZCore

final class MediaCacheUsageRulesTests: XCTestCase {
    private func usage(_ files: [(String, Int64)], sidecars: Set<String>) -> MediaCacheUsageRules.Usage {
        MediaCacheUsageRules.usage(
            files: files.map { MediaCacheUsageRules.FileEntry(fileName: $0.0, bytes: $0.1) },
            sidecarKeys: sidecars
        )
    }

    func testEmptyInputIsZero() {
        let result = usage([], sidecars: [])
        XCTAssertEqual(result.count, 0)
        XCTAssertEqual(result.bytes, 0)
    }

    func testCountsValidEntriesAndExcludesOrphans() {
        let result = usage(
            [
                ("a.flac", 1_000),
                ("a.json", 200),
                ("b.mp3", 2_000),
                ("b.json", 300),
                ("c.m4a", 3_000),
                ("d.json", 50),
            ],
            sidecars: ["a", "b", "d"]
        )
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result.bytes, 3_000)
    }

    func testSidecarBytesAreNeverCounted() {
        let result = usage(
            [("a.flac", 4_096), ("a.json", 9_999)],
            sidecars: ["a"]
        )
        XCTAssertEqual(result, MediaCacheUsageRules.Usage(count: 1, bytes: 4_096))
    }

    func testAudioWithoutSidecarIsNotCounted() {
        let result = usage(
            [("lonely.flac", 8_000), ("other.json", 12)],
            sidecars: ["other"]
        )
        XCTAssertEqual(result.count, 0)
        XCTAssertEqual(result.bytes, 0)
    }

    func testPlayableExtensionMatchingIsCaseInsensitive() {
        let result = usage(
            [("Song.FLAC", 2_048), ("Song.JSON", 100), ("x.MP3", 512), ("x.json", 10)],
            sidecars: ["Song", "x"]
        )
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result.bytes, 2_560)
    }

    func testNonPlayableExtensionsAreIgnoredEvenWithSidecar() {
        let result = usage(
            [
                ("lossless.ape", 5_000),
                ("lossless.json", 10),
                ("notes.txt", 20),
                ("notes.json", 5),
                ("clip.ogg", 700),
                ("clip.json", 7),
            ],
            sidecars: ["lossless", "notes", "clip"]
        )
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.bytes, 700)
    }

    func testDottedFileNameSharesKeyWithSidecar() {
        let result = usage(
            [("track.v2.flac", 4_321), ("track.v2.json", 80)],
            sidecars: ["track.v2"]
        )
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.bytes, 4_321)
    }

    func testDuplicateAudioForSameKeyCountsOnceButSumsAllAudioBytes() {
        let result = usage(
            [
                ("a.flac", 1_000),
                ("a.mp3", 400),
                ("a.json", 60),
                ("b.flac", 2_000),
                ("b.json", 70),
            ],
            sidecars: ["a", "b"]
        )
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result.bytes, 3_400)
    }

    func testSidecarKeyMatchIsExact() {
        let result = usage(
            [("Song.flac", 1_000), ("Song.json", 10)],
            sidecars: ["song"]
        )
        XCTAssertEqual(result.count, 0)
        XCTAssertEqual(result.bytes, 0)
    }

    func testZeroByteAudioWithSidecarIsStillAValidEntry() {
        let result = usage(
            [("empty.mp3", 0), ("empty.json", 12)],
            sidecars: ["empty"]
        )
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.bytes, 0)
    }

    func testPlayableExtensionsComeFromStreamPolicy() {
        XCTAssertEqual(
            MediaCacheUsageRules.playableExtensions,
            Set(StreamPolicies.playableContainers.map(\.fileExtension))
        )
        XCTAssertEqual(
            MediaCacheUsageRules.playableExtensions,
            ["mp3", "m4a", "aac", "flac", "wav", "ogg"]
        )
    }
}
