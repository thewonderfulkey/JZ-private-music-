import XCTest
@testable import JZCore

/// 助眠资产纯规则：文件名、占用（只计可播扩展名）、LRU 淘汰计划、取流校验（FR-SLEEP-005/008；G01/G03）。
final class SleepAssetRulesTests: XCTestCase {
    // MARK: - 测试夹具（真实魔数；不在产品代码里造第二张容器/扩展名表）

    private func mp3Data(size: Int = 64) -> Data {
        var data = Data("ID3".utf8)
        if size > data.count { data.append(Data(repeating: 0x00, count: size - data.count)) }
        return data
    }

    private func mp3FrameData(size: Int = 64) -> Data {
        var data = Data([0xFF, 0xFB, 0x90, 0x64])
        if size > data.count { data.append(Data(repeating: 0x00, count: size - data.count)) }
        return data
    }

    private func wavData(size: Int = 64) -> Data {
        var data = Data("RIFF".utf8)
        data.append(contentsOf: [0x24, 0x00, 0x00, 0x00])
        data.append(Data("WAVE".utf8))
        data.append(Data("fmt ".utf8))
        if size > data.count { data.append(Data(repeating: 0x00, count: size - data.count)) }
        return data
    }

    private func htmlData() -> Data {
        Data("<!DOCTYPE html><html><body>not audio</body></html>".utf8)
    }

    private func fact(name: String, bytes: Int64, at seconds: TimeInterval) -> SleepAssetRules.FileFacts {
        SleepAssetRules.FileFacts(name: name, bytes: bytes,
                                  modifiedAt: Date(timeIntervalSince1970: seconds))
    }

    // MARK: - fileName（真实扩展名落盘，不写死 mp3）

    func testFileNameUsesCatalogExtension() {
        XCTAssertEqual(SleepAssetRules.fileName(id: "heavy-rain", fileExtension: "mp3"), "heavy-rain.mp3")
        XCTAssertEqual(SleepAssetRules.fileName(id: "white-noise", fileExtension: "wav"), "white-noise.wav")
        XCTAssertEqual(SleepAssetRules.fileName(id: "pink-noise", fileExtension: "wav"), "pink-noise.wav")
        XCTAssertEqual(SleepAssetRules.fileName(id: "brown-noise", fileExtension: "wav"), "brown-noise.wav")
    }

    func testFileNameNormalizesExtension() {
        XCTAssertEqual(SleepAssetRules.fileName(id: "rain-on-window", fileExtension: "MP3"), "rain-on-window.mp3")
        XCTAssertEqual(SleepAssetRules.fileName(id: "rain-on-window", fileExtension: ".wav"), "rain-on-window.wav")
        XCTAssertEqual(SleepAssetRules.fileName(id: "rain-on-window", fileExtension: "  Wav  "), "rain-on-window.wav")
    }

    func testFileNameWithEmptyExtensionKeepsIDOnly() {
        XCTAssertEqual(SleepAssetRules.fileName(id: "rain-on-window", fileExtension: ""), "rain-on-window")
        XCTAssertEqual(SleepAssetRules.fileName(id: "rain-on-window", fileExtension: " . "), "rain-on-window")
    }

    // MARK: - 可播扩展名（与 SleepPolicies.playableExtensions 同源，不另写表）

    func testIsPlayableFileOnlyAcceptsSleepPolicyExtensions() {
        XCTAssertTrue(SleepAssetRules.isPlayableFile("heavy-rain.mp3"))
        XCTAssertTrue(SleepAssetRules.isPlayableFile("white-noise.wav"))
        XCTAssertTrue(SleepAssetRules.isPlayableFile("UPPER.WAV"))
        XCTAssertTrue(SleepAssetRules.isPlayableFile("a.m4a"))
        XCTAssertFalse(SleepAssetRules.isPlayableFile("a.txt"))
        XCTAssertFalse(SleepAssetRules.isPlayableFile("a.mgg"))
        XCTAssertFalse(SleepAssetRules.isPlayableFile("a.mp4"))
        XCTAssertFalse(SleepAssetRules.isPlayableFile("mp3"))
        XCTAssertFalse(SleepAssetRules.isPlayableFile(""))
        for ext in SleepPolicies.playableExtensions {
            XCTAssertTrue(SleepAssetRules.isPlayableFile("sound.\(ext)"), "ext=\(ext)")
        }
    }

    // MARK: - usage（只计 playable 扩展名，返回 count+bytes）

    func testUsageCountsOnlyPlayableExtensions() {
        let files = [
            fact(name: "a.mp3", bytes: 100, at: 1),
            fact(name: "b.wav", bytes: 200, at: 2),
            fact(name: "c.txt", bytes: 999, at: 3),
            fact(name: "d.m4a", bytes: 50, at: 4),
            fact(name: "e.flac", bytes: 25, at: 5),
            fact(name: "f.mgg", bytes: 500, at: 6),
            fact(name: "noext", bytes: 77, at: 7),
            fact(name: "g.MP3", bytes: 10, at: 8),
        ]
        let usage = SleepAssetRules.usage(files: files)
        XCTAssertEqual(usage.count, 5)
        XCTAssertEqual(usage.bytes, 385)
    }

    func testUsageOfEmptyListIsZero() {
        let usage = SleepAssetRules.usage(files: [])
        XCTAssertEqual(usage, SleepAssetRules.Usage(count: 0, bytes: 0))
    }

    func testUsageIgnoresNonPlayableFilesCompletely() {
        let files = [
            fact(name: "junk.txt", bytes: 10_000, at: 1),
            fact(name: "cover.jpg", bytes: 20_000, at: 2),
            fact(name: "partial.mp3.tmp", bytes: 30_000, at: 3),
        ]
        let usage = SleepAssetRules.usage(files: files)
        XCTAssertEqual(usage.count, 0)
        XCTAssertEqual(usage.bytes, 0)
    }

    // MARK: - evictionPlan（按 modifiedAt 升序删到 ≤ limit；不删非 playable）

    func testCacheLimitConst() {
        XCTAssertEqual(SleepPolicies.cacheMaxBytes, 200 * 1024 * 1024)
        XCTAssertEqual(SleepPolicies.maxAssetBytes, 200 * 1024 * 1024)
        XCTAssertEqual(SleepPolicies.cacheMaxBytes, 209_715_200)
    }

    func testEvictionPlanReturnsEmptyWhenUnderLimit() {
        let files = [fact(name: "a.mp3", bytes: 40, at: 1), fact(name: "b.mp3", bytes: 40, at: 2)]
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 100), [])
    }

    func testEvictionPlanReturnsEmptyWhenExactlyAtLimit() {
        let files = [fact(name: "a.mp3", bytes: 50, at: 1), fact(name: "b.mp3", bytes: 50, at: 2)]
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 100), [])
    }

    func testEvictionOrderOldestFirstUntilLimit() {
        let files = [
            fact(name: "a.mp3", bytes: 40, at: 1),
            fact(name: "b.mp3", bytes: 40, at: 2),
            fact(name: "c.mp3", bytes: 40, at: 3),
            fact(name: "d.mp3", bytes: 40, at: 4),
        ]
        // total=160, limit=100 → 删 a(120) 再删 b(80≤100)
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 100), ["a.mp3", "b.mp3"])
    }

    func testEvictionPlanSortsByModifiedAtNotInputOrder() {
        let files = [
            fact(name: "newest.mp3", bytes: 60, at: 300),
            fact(name: "oldest.mp3", bytes: 60, at: 100),
            fact(name: "middle.mp3", bytes: 60, at: 200),
        ]
        // total=180, limit=100 → 删 oldest(120) 再删 middle(60≤100)
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 100),
                       ["oldest.mp3", "middle.mp3"])
    }

    func testEvictionPlanTieBreaksByName() {
        let files = [
            fact(name: "b.mp3", bytes: 60, at: 10),
            fact(name: "a.mp3", bytes: 60, at: 10),
            fact(name: "c.mp3", bytes: 60, at: 10),
        ]
        // 同 mtime：按 name 升序 → a, b 被删 → 剩 c(60≤100)
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 100), ["a.mp3", "b.mp3"])
    }

    func testEvictionPlanReturnsEmptyWhenLimitIsZeroAndNothingPlayable() {
        let files = [fact(name: "junk.txt", bytes: 500, at: 1)]
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 0), [])
    }

    func testEvictionPlanIgnoresNonPlayableFiles() {
        let files = [
            fact(name: "junk.txt", bytes: 500, at: 0),
            fact(name: "a.mp3", bytes: 60, at: 1),
            fact(name: "b.mp3", bytes: 60, at: 2),
        ]
        // 只算 playable 的 120B；删 a 后 60≤100；junk.txt 不计入也不在删除计划里
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 100), ["a.mp3"])
    }

    func testEvictionPlanDeletesSingleOversizeFileEvenWhenAlone() {
        let files = [fact(name: "huge.mp3", bytes: 150, at: 1)]
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 100), ["huge.mp3"])
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: [], limit: 100), [])
    }

    func testEvictionPlanUsesCachePolicyLimitByDefault() {
        let mb: Int64 = 1024 * 1024
        let hundredMB: Int64 = 100 * mb
        let two = [
            fact(name: "a.mp3", bytes: hundredMB, at: 1),
            fact(name: "b.mp3", bytes: hundredMB, at: 2),
        ]
        XCTAssertEqual(two.reduce(Int64(0)) { $0 + $1.bytes }, SleepPolicies.cacheMaxBytes)
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: two), [])
        let three = two + [fact(name: "c.mp3", bytes: hundredMB, at: 3)]
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: three), ["a.mp3"])
    }

    func testEvictionPlanRespectsSmallInjectedLimitUsedByTests() {
        // 纯规则允许注入小上限；产品调用方传 SleepPolicies.cacheMaxBytes（见上一条）
        let files = [
            fact(name: "a.wav", bytes: 5, at: 1),
            fact(name: "b.wav", bytes: 5, at: 2),
            fact(name: "c.wav", bytes: 5, at: 3),
        ]
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 10), ["a.wav"])
        XCTAssertEqual(SleepAssetRules.evictionPlan(files: files, limit: 4), ["a.wav", "b.wav", "c.wav"])
    }

    // MARK: - validate：接受 mp3/wav（嗅探优先）

    func testValidateAcceptsMP3BySniff() {
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "audio/mpeg"],
                                              body: mp3Data(), maxBytes: 1_000))
        XCTAssertNil(SleepAssetRules.validate(status: 200, headers: [:], body: mp3Data(), maxBytes: 1_000))
        XCTAssertNil(SleepAssetRules.validate(status: 200, headers: [:], body: mp3FrameData(), maxBytes: 1_000))
    }

    func testValidateAcceptsWAVBySniff() {
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "audio/wav"],
                                              body: wavData(), maxBytes: 1_000))
        XCTAssertNil(SleepAssetRules.validate(status: 200, headers: [:], body: wavData(), maxBytes: 1_000))
    }

    func testValidateAcceptsAny2xxStatus() {
        for status in [200, 201, 202, 206, 299] {
            XCTAssertNil(SleepAssetRules.validate(status: status, headers: ["Content-Type": "audio/mpeg"],
                                                  body: mp3Data(), maxBytes: 1_000), "status=\(status)")
        }
    }

    func testValidateSniffTakesPriorityOverContentType() {
        // 源换 CDN 后给 application/octet-stream：只要嗅出 mp3/wav 就接受
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "application/octet-stream"],
                                              body: mp3Data(), maxBytes: 1_000))
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "application/octet-stream"],
                                              body: wavData(), maxBytes: 1_000))
        // 即使 content-type 写错，真实音频字节仍接受
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "text/plain"],
                                              body: mp3Data(), maxBytes: 1_000))
    }

    func testValidateAcceptsAudioContentTypeEvenWithoutSniffableMagic() {
        let opaque = Data([0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07])
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "audio/mpeg"],
                                              body: opaque, maxBytes: 1_000))
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "audio/x-wav; charset=binary"],
                                              body: opaque, maxBytes: 1_000))
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "audio/x-custom"],
                                              body: opaque, maxBytes: 1_000))
    }

    func testValidateTreatsOctetStreamAndMpegAsAudioDeclaration() {
        // lead 契约修正：sniff unknown 且 content-type 非 audio/* / octet-stream / mpeg 才判非音频
        let opaque = Data([0x00, 0x01, 0x02, 0x03])
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "application/octet-stream"],
                                              body: opaque, maxBytes: 1_000))
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "application/x-mpegURL"],
                                              body: opaque, maxBytes: 1_000))
    }

    func testValidateHeaderLookupIsCaseInsensitive() {
        let opaque = Data([0x00, 0x01, 0x02, 0x03])
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["CONTENT-TYPE": "AUDIO/MPEG"],
                                              body: opaque, maxBytes: 1_000))
        XCTAssertEqual(SleepAssetRules.validate(status: 200,
                                                headers: ["CONTENT-TYPE": "TEXT/HTML"],
                                                body: htmlData(), maxBytes: 1_000),
                       .fakeHTTP200)
    }

    // MARK: - validate：拒绝非 2xx / 空 / 超限 / HTML / 非音频 / 加密

    func testValidateRejectsNon2xx() {
        XCTAssertEqual(SleepAssetRules.validate(status: 404, headers: ["Content-Type": "audio/mpeg"],
                                                body: mp3Data(), maxBytes: 1_000), .httpStatus(404))
        XCTAssertEqual(SleepAssetRules.validate(status: 500, headers: [:],
                                                body: htmlData(), maxBytes: 1_000), .httpStatus(500))
        XCTAssertEqual(SleepAssetRules.validate(status: 403, headers: [:],
                                                body: Data(), maxBytes: 1_000), .httpStatus(403))
        XCTAssertEqual(SleepAssetRules.validate(status: 199, headers: [:],
                                                body: mp3Data(), maxBytes: 1_000), .httpStatus(199))
        XCTAssertEqual(SleepAssetRules.validate(status: 300, headers: [:],
                                                body: mp3Data(), maxBytes: 1_000), .httpStatus(300))
        XCTAssertEqual(SleepAssetRules.validate(status: 302, headers: [:],
                                                body: mp3Data(), maxBytes: 1_000), .httpStatus(302))
    }

    func testValidateRejectsEmptyBody() {
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "audio/mpeg"],
                                                body: Data(), maxBytes: 1_000), .decodeFailed)
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: [:],
                                                body: Data(), maxBytes: 1_000), .decodeFailed)
    }

    func testValidateRejectsBodyOverMaxBytes() {
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "audio/mpeg"],
                                                body: mp3Data(size: 101), maxBytes: 100),
                       .unknown("sleep-asset-too-large"))
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "audio/mpeg"],
                                                body: mp3Data(size: 100), maxBytes: 100), nil)
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "audio/mpeg"],
                                                body: mp3Data(size: 100), maxBytes: 99),
                       .unknown("sleep-asset-too-large"))
    }

    func testValidateUsesMaxAssetPolicyByDefault() {
        XCTAssertEqual(SleepPolicies.maxAssetBytes, 200 * 1024 * 1024)
        // 不真分配 200MB：用注入上限验证边界语义；默认值与策略常量由 SleepPoliciesTests 钉住
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "audio/mpeg"],
                                                body: mp3Data(size: 64)),
                       nil)
    }

    func testValidateRejectsHTMLDisguisedAsAudio() {
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "audio/mpeg"],
                                                body: htmlData(), maxBytes: 1_000), .fakeHTTP200)
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "text/html"],
                                                body: htmlData(), maxBytes: 1_000), .fakeHTTP200)
        var bom = Data([0xEF, 0xBB, 0xBF])
        bom.append(Data("  <html><head></head><body>oops</body></html>".utf8))
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "application/octet-stream"],
                                                body: bom, maxBytes: 1_000), .fakeHTTP200)
        let xml = Data("<?xml version=\"1.0\"?><rss></rss>".utf8)
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "audio/mpeg"],
                                                body: xml, maxBytes: 1_000), .fakeHTTP200)
    }

    func testValidateRejectsEncryptedPackages() {
        var qmc = Data("QMC0".utf8)
        qmc.append(Data(repeating: 0x11, count: 32))
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "application/octet-stream"],
                                                body: qmc, maxBytes: 1_000), .encryptedRejected)
        var o4m = Data("O4M ".utf8)
        o4m.append(Data(repeating: 0x22, count: 32))
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "audio/mpeg"],
                                                body: o4m, maxBytes: 1_000), .encryptedRejected)
    }

    func testValidateRejectsNonAudio() {
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "text/plain"],
                                                body: Data("hello, not audio".utf8), maxBytes: 1_000),
                       .decodeFailed)
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "application/json"],
                                                body: Data("{\"error\":\"missing\"}".utf8), maxBytes: 1_000),
                       .decodeFailed)
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "application/pdf"],
                                                body: Data("%PDF-1.4 fake".utf8), maxBytes: 1_000),
                       .decodeFailed)
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: [:],
                                                body: Data([0x00, 0x01, 0x02, 0x03]), maxBytes: 1_000),
                       .decodeFailed)
    }

    func testValidateRejectsNonAudioEvenWhenContentTypeSaysOctetStreamIsNotAudio() {
        // 反例钉住：octet-stream + 不可嗅探字节按 lead 口径接受（不做二次否决）；
        // 真正的非音频靠 sniff 已知或 content-type 判定（见 testValidateRejectsNonAudio）。
        let opaque = Data([0x00, 0x01, 0x02, 0x03])
        XCTAssertNil(SleepAssetRules.validate(status: 200,
                                              headers: ["Content-Type": "application/octet-stream"],
                                              body: opaque, maxBytes: 1_000))
    }

    func testValidateEmptyBodyBeatsSizeAndMarkupChecks() {
        // 空 body 既非 HTML 也不超限 → decodeFailed；顺序：status → empty → size → markup → encrypted → audio
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "text/html"],
                                                body: Data(), maxBytes: 0), .decodeFailed)
    }

    func testValidateOversizeBeatsMarkupCheck() {
        var big = Data(repeating: 0x00, count: 20)
        big.append(Data("<html>".utf8))
        XCTAssertEqual(SleepAssetRules.validate(status: 200, headers: ["Content-Type": "text/html"],
                                                body: big, maxBytes: 10),
                       .unknown("sleep-asset-too-large"))
    }
}
