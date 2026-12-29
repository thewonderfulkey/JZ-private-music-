import XCTest
@testable import JZCore

final class StreamRulesTests: XCTestCase {
    // MARK: - 容器嗅探（FR-SRC-004）

    func testSniffRecognizesEverySupportedContainer() {
        XCTAssertEqual(StreamVerifier.sniffContainer(head: Array("fLaC".utf8)), .flac)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: Array("OggS".utf8)), .ogg)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: Array("RIFF".utf8) + [0, 0, 0, 0] + Array("WAVE".utf8)),
                       .wav)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: [0, 0, 0, 0] + Array("ftypM4A ".utf8)), .m4a)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: Array("ID3".utf8) + [4, 0]), .mp3)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: [0xFF, 0xFB, 0x90, 0x00]), .mp3)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: [0xFF, 0xF1, 0x50, 0x80]), .aac)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: Array("MAC ".utf8)), .ape)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: Array("garbage".utf8)), .unknown)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: []), .unknown)
    }

    func testSniffFindsContainerBehindLeadingJunk() {
        let head = Array(repeating: UInt8(0), count: 8) + Array("fLaC".utf8)
        XCTAssertEqual(StreamVerifier.sniffContainer(head: head), .flac)
    }

    // MARK: - 假 200 / 加密 / 占位（FR-SRC-006）

    func testMarkupIsRejected() {
        XCTAssertTrue(StreamVerifier.looksLikeMarkup(head: Array("<!DOCTYPE html>".utf8)))
        XCTAssertTrue(StreamVerifier.looksLikeMarkup(head: Array("\n<html><body>".utf8)))
        XCTAssertTrue(StreamVerifier.looksLikeMarkup(head: Array("<?xml version".utf8)))
        XCTAssertFalse(StreamVerifier.looksLikeMarkup(head: [0xFF, 0xFB, 0x90, 0x00]))
        XCTAssertFalse(StreamVerifier.looksLikeMarkup(head: []))
    }

    func testEncryptedPackagesAreRejected() {
        let mgg = URL(string: "https://x.example/a.mgg")!
        XCTAssertTrue(StreamVerifier.isEncryptedPackage(url: mgg, head: []))
        let qmc = URL(string: "https://x.example/a.flac")!
        XCTAssertTrue(StreamVerifier.isEncryptedPackage(url: qmc, head: Array("QMC0".utf8)))
        let plain = URL(string: "https://x.example/a.mp3")!
        XCTAssertFalse(StreamVerifier.isEncryptedPackage(url: plain, head: [0xFF, 0xFB]))
    }

    func testPlaceholderDetectedOnlyWhenDurationSuggestsRealSong() {
        // 3 分钟的歌，文件却只有占位音大小 → 占位
        XCTAssertTrue(StreamVerifier.isPlaceholder(
            totalBytes: StreamPolicies.placeholderBytes, expectedDuration: 180))
        // 本身就是 30 秒的短音频 → 不按占位处理
        XCTAssertFalse(StreamVerifier.isPlaceholder(
            totalBytes: StreamPolicies.placeholderBytes, expectedDuration: 30))
        // 体积正常 → 不是占位
        XCTAssertFalse(StreamVerifier.isPlaceholder(totalBytes: 7_000_000, expectedDuration: 180))
    }

    // MARK: - 码率反推（FR-SRC-005）

    func testBitrateIsBytesTimesEightOverDuration() {
        // 1,000,000 B / 250 s = 32 kbps
        XCTAssertEqual(StreamVerifier.kbps(totalBytes: 1_000_000, duration: 250), 32)
        // 8,000,000 B / 200 s = 320 kbps
        XCTAssertEqual(StreamVerifier.kbps(totalBytes: 8_000_000, duration: 200), 320)
        XCTAssertEqual(StreamVerifier.kbps(totalBytes: 0, duration: 200), 0)
        XCTAssertEqual(StreamVerifier.kbps(totalBytes: 100, duration: 0), 0)
    }

    func testImplausibleBitrateIsRejectedByContainerCeiling() {
        XCTAssertFalse(StreamVerifier.isPlausible(kbps: 20, container: .mp3))
        XCTAssertTrue(StreamVerifier.isPlausible(kbps: 320, container: .mp3))
        XCTAssertFalse(StreamVerifier.isPlausible(kbps: 5_300, container: .mp3))
        XCTAssertTrue(StreamVerifier.isPlausible(kbps: 900, container: .flac))
        XCTAssertFalse(StreamVerifier.isPlausible(kbps: 9_000, container: .flac))
    }

    func testDurationMismatchUsesSameRecordingTolerance() {
        XCTAssertTrue(StreamVerifier.durationMismatch(actual: 200, declared: 230))
        XCTAssertFalse(StreamVerifier.durationMismatch(actual: 200, declared: 210))
        XCTAssertFalse(StreamVerifier.durationMismatch(actual: 0, declared: 210))
    }

    // MARK: - 准入闸（FR-SRC-004/005/006）

    private func candidate(_ url: String = "https://x.example/a.mp3",
                           container: AudioContainer? = nil) -> StreamCandidate {
        StreamCandidate(url: URL(string: url)!, backend: "test",
                        declaredContainer: container)
    }

    private func facts(_ container: AudioContainer, bytes: Int64, kbps: Int64) -> AudioFacts {
        AudioFacts(container: container, totalBytes: bytes, measuredKbps: kbps,
                   measuredDuration: nil, method: .rangeSniff)
    }

    func testAdmitsHealthyMp3() {
        let result = StreamVerifier.admit(candidate(), facts: facts(.mp3, bytes: 8_000_000, kbps: 320),
                                          expectedDuration: 200)
        guard case .admitted(let admitted) = result else {
            return XCTFail("健康 mp3 应被准入")
        }
        XCTAssertEqual(admitted.container, .mp3)
        XCTAssertEqual(admitted.measuredKbps, 320)
    }

    func testRejectsPlaceholderAudio() {
        let result = StreamVerifier.admit(
            candidate(),
            facts: facts(.mp3, bytes: StreamPolicies.placeholderBytes, kbps: 8),
            expectedDuration: 200)
        XCTAssertEqual(result, .rejected(.placeholderRejected))
    }

    func testRejectsEncryptedURL() {
        let result = StreamVerifier.admit(
            candidate("https://x.example/a.mgg"),
            facts: facts(.mp3, bytes: 8_000_000, kbps: 320),
            expectedDuration: 200)
        XCTAssertEqual(result, .rejected(.encryptedRejected))
    }

    func testRejectsFakeLosslessBitrate() {
        // 自称无损，实际反推出 5300 kbps 的 mp3 → 物理不合理
        let result = StreamVerifier.admit(
            candidate(),
            facts: facts(.mp3, bytes: 94_000_000, kbps: 5_300),
            expectedDuration: 200)
        XCTAssertEqual(result, .rejected(.verifyFailed))
    }

    func testUnknownContainerFallsBackToDeclaredContainer() {
        let result = StreamVerifier.admit(
            candidate(container: .mp3),
            facts: facts(.unknown, bytes: 8_000_000, kbps: 320),
            expectedDuration: 200)
        guard case .admitted(let admitted) = result else {
            return XCTFail("unknown 容器 + 自报 mp3 应放行")
        }
        XCTAssertEqual(admitted.container, .mp3)
    }

    func testRejectsLegacyApeContainerThatAVPlayerCannotPlay() {
        // APE 是合法无损容器但 iOS AVPlayer 播不了 → 必须在准入处拒收
        let result = StreamVerifier.admit(
            candidate(),
            facts: AudioFacts(container: .ape, totalBytes: 8_000_000, measuredKbps: 320,
                              measuredDuration: nil, method: .rangeSniff),
            expectedDuration: 200)
        XCTAssertEqual(result, .rejected(.verifyFailed))
    }

    // MARK: - 坏源黑名单（FR-SRC-007）

    func testBlacklistClearsWhenTrackChanges() {
        let a = TrackID(platform: "qq", raw: "1")
        var list = SourceBlacklist()
        list.begin(a)
        list.add(track: a, url: URL(string: "https://x/1.mp3")!)
        XCTAssertTrue(list.contains(track: a, url: URL(string: "https://x/1.mp3")!))
        XCTAssertEqual(list.count(for: a), 1)

        list.begin(TrackID(platform: "qq", raw: "2"))
        XCTAssertEqual(list.count(for: a), 0)
    }

    func testBlacklistStopsAfterThreeSources() {
        let a = TrackID(platform: "qq", raw: "1")
        var list = SourceBlacklist()
        list.begin(a)
        for index in 0..<StreamPolicies.maxSameSongSwitches {
            XCTAssertFalse(list.exhausted(for: a))
            list.add(track: a, url: URL(string: "https://x/\(index).mp3")!)
        }
        XCTAssertTrue(list.exhausted(for: a))
    }

    func testBlacklistDoesNotDuplicateSameURL() {
        let a = TrackID(platform: "qq", raw: "1")
        var list = SourceBlacklist()
        list.begin(a)
        let url = URL(string: "https://x/1.mp3")!
        list.add(track: a, url: url)
        list.add(track: a, url: url)
        XCTAssertEqual(list.count(for: a), 1)
    }

    // MARK: - 质量择优（FR-SRC-001）

    private func audio(kbps: Int64, container: AudioContainer, origin: AudioOrigin = .network) -> ResolvedAudio {
        ResolvedAudio(url: URL(string: "https://x/\(kbps).mp3")!, backend: "test",
                      facts: AudioFacts(container: container, totalBytes: 1, measuredKbps: kbps,
                                        measuredDuration: nil, method: .rangeSniff),
                      identity: .same(.exactTitle), origin: origin)
    }

    func testTierIsDerivedFromMeasuredKbps() {
        XCTAssertEqual(QualityPicker.tier(for: 320, container: .mp3), .high)
        XCTAssertEqual(QualityPicker.tier(for: 128, container: .mp3), .standard)
        XCTAssertEqual(QualityPicker.tier(for: 900, container: .flac), .lossless)
    }

    func testHighTierPreferredOverStandard() {
        let high = audio(kbps: 320, container: .mp3)
        let standard = audio(kbps: 128, container: .mp3)
        XCTAssertEqual(QualityPicker.best([standard, high], want: .high), high)
    }

    func testLosslessOnlyWinsWhenAskedFor() {
        let lossless = audio(kbps: 900, container: .flac)
        let high = audio(kbps: 320, container: .mp3)
        XCTAssertEqual(QualityPicker.best([lossless, high], want: .high), high)
        XCTAssertEqual(QualityPicker.best([lossless, high], want: .lossless), lossless)
    }

    func testLocalOriginBreaksTies() {
        let local = audio(kbps: 320, container: .mp3, origin: .playbackCache)
        let remote = audio(kbps: 320, container: .mp3, origin: .network)
        XCTAssertEqual(QualityPicker.best([remote, local], want: .high), local)
    }

    /// 下载档位满足判定（2026-12-29）：无损必须真无损容器+码率；高品允许高品或无损；标准任意可播。
    func testSatisfiesRequiresRequestedTier() {
        let lossless = audio(kbps: 900, container: .flac)
        let high = audio(kbps: 320, container: .mp3)
        let standard = audio(kbps: 128, container: .mp3)
        XCTAssertTrue(QualityPicker.satisfies(lossless, want: .lossless))
        XCTAssertFalse(QualityPicker.satisfies(high, want: .lossless),
                       "320k mp3 不能满足无损档")
        XCTAssertFalse(QualityPicker.satisfies(standard, want: .lossless))
        XCTAssertTrue(QualityPicker.satisfies(lossless, want: .high), "只有无损源时允许高品用无损（D-03）")
        XCTAssertTrue(QualityPicker.satisfies(high, want: .high))
        XCTAssertFalse(QualityPicker.satisfies(standard, want: .high))
        XCTAssertTrue(QualityPicker.satisfies(standard, want: .standard))
    }

    /// 选无损时真无损必须严格压过 320k（与候选顺序无关）；此前 100 打平，先到的 320k 会被当成无损。
    func testLosslessBeatsHighForLosslessRequestInAnyOrder() {
        let lossless = audio(kbps: 900, container: .flac)
        let high = audio(kbps: 320, container: .mp3)
        XCTAssertEqual(QualityPicker.best([high, lossless], want: .lossless), lossless)
        XCTAssertEqual(QualityPicker.best([lossless, high], want: .lossless), lossless)
        XCTAssertEqual(QualityPicker.best([lossless, high], want: .high), high,
                       "选高品仍按 D-03：320k 优先、无损兜底")
    }

}
