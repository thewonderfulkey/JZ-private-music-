import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// 识曲纯协议（不联网）：酷狗签名/请求/解析、网易表单/请求/解析、FingerprintPCM 字节向量。
final class RecognizeProtocolTests: XCTestCase {
    // MARK: - 酷狗：签名 golden（与旧版公式逐字节一致）

    private let goldenNow = 1_700_000_000_000
    private let goldenBody = Data([0, 1, 2, 3, 255, 127, 128, 0])

    func testKugouSignatureGoldenMatchesLegacyFormula() {
        XCTAssertEqual(KugouRecognizeProtocol.endpoint,
                       "https://gateway.kugou.com/fingerprint.service/v1/music_trackid_mulit")
        XCTAssertEqual(KugouRecognizeProtocol.salt, "LnT6xpN3khm36zse0QzvmgTZ3waWdRSA")
        XCTAssertEqual(KugouRecognizeProtocol.userAgent, "KuGou/11490 (Android)")
        XCTAssertEqual(KugouRecognizeProtocol.appid, "3116")
        XCTAssertEqual(KugouRecognizeProtocol.clientver, "11070")

        // mid = md5("1700000000000")；参数按 key 升序拼接；签名 = md5(salt + joined + body + salt)。
        XCTAssertEqual(Digest.md5Hex("\(goldenNow)"), "faa48af05e71e97fade8497f01a2bddf")
        XCTAssertEqual(KugouRecognizeProtocol.paramsString(nowMillis: goldenNow),
                       "appid=3116area_code=1clienttime=1700000000clientver=11070dfid=-fpid=1700000000000include_unpublish=1mid=faa48af05e71e97fade8497f01a2bddfmulti_result=1useid=0uuid=-")
        XCTAssertEqual(
            KugouRecognizeProtocol.signature(
                paramsString: KugouRecognizeProtocol.paramsString(nowMillis: goldenNow),
                body: goldenBody),
            "3a13e30f4f8efd603a5f0997fe90506b")
        // 空 body 的 golden（同一组参数）。
        XCTAssertEqual(
            KugouRecognizeProtocol.signature(
                paramsString: KugouRecognizeProtocol.paramsString(nowMillis: goldenNow),
                body: Data()),
            "eef2e171213fd308cfdeab3b4177c84b")
    }

    func testKugouSignatureIsDeterministicAndSensitiveToInputs() {
        let joined = KugouRecognizeProtocol.paramsString(nowMillis: goldenNow)
        let base = KugouRecognizeProtocol.signature(paramsString: joined, body: goldenBody)
        XCTAssertEqual(KugouRecognizeProtocol.signature(paramsString: joined, body: goldenBody), base)
        XCTAssertNotEqual(KugouRecognizeProtocol.signature(paramsString: joined + "x", body: goldenBody), base)
        XCTAssertNotEqual(KugouRecognizeProtocol.signature(paramsString: joined, body: goldenBody + Data([1])), base)
        XCTAssertNotEqual(KugouRecognizeProtocol.signature(paramsString: joined, body: goldenBody),
                          KugouRecognizeProtocol.signature(
                            paramsString: KugouRecognizeProtocol.paramsString(nowMillis: goldenNow + 1000),
                            body: goldenBody))
    }

    func testKugouMakeRequestParamsOrderEncodingAndHeaders() {
        let request = KugouRecognizeProtocol.makeRequest(pcm: goldenBody, nowMillis: goldenNow)
        guard let url = request.url else { return XCTFail("URL 应可构造") }
        let absolute = url.absoluteString
        XCTAssertTrue(absolute.hasPrefix(KugouRecognizeProtocol.endpoint + "?"))
        XCTAssertEqual(request.headers, [
            "User-Agent": "KuGou/11490 (Android)",
            "mid": "faa48af05e71e97fade8497f01a2bddf",
            "dfid": "-",
        ])

        guard let query = absolute.components(separatedBy: "?").last else { return XCTFail("缺 query") }
        let parts = query.components(separatedBy: "&")
        XCTAssertEqual(parts.count, 12)
        // 参数按 key 字典序升序（"appid" < "area_code"，与旧版 sort 一致），signature 追加在最后。
        XCTAssertEqual(parts.map { String($0.split(separator: "=", maxSplits: 1).first ?? "") },
                       ["appid", "area_code", "clienttime", "clientver", "dfid", "fpid",
                        "include_unpublish", "mid", "multi_result", "useid", "uuid", "signature"])
        XCTAssertTrue(parts.contains("area_code=1"))
        XCTAssertTrue(parts.contains("appid=3116"))
        XCTAssertTrue(parts.contains("clienttime=1700000000"))
        XCTAssertTrue(parts.contains("clientver=11070"))
        XCTAssertTrue(parts.contains("dfid=-"))
        XCTAssertTrue(parts.contains("fpid=1700000000000"))
        XCTAssertTrue(parts.contains("include_unpublish=1"))
        XCTAssertTrue(parts.contains("mid=faa48af05e71e97fade8497f01a2bddf"))
        XCTAssertTrue(parts.contains("multi_result=1"))
        XCTAssertTrue(parts.contains("useid=0"))
        XCTAssertTrue(parts.contains("uuid=-"))
        XCTAssertTrue(parts.contains("signature=3a13e30f4f8efd603a5f0997fe90506b"))
    }

    // MARK: - 酷狗：解析

    private func kugouJSON(_ items: [[String: Any]], errorCode: Int = 0) -> Data {
        let root: [String: Any] = ["error_code": errorCode, "data": items]
        return Data(try! JSONSerialization.data(withJSONObject: root)) // test-only helper
    }

    func testKugouParseNormalPreservesOrderAndFields() {
        let data = kugouJSON([
            [
                "songname": " 晴天 ",
                "singername": "周杰伦、费玉清",
                "album": [["albumname": " 叶惠美 "]],
                "timelength_320": 0,
                "timelength_128": 269_000,
                "timelength_high": 240_000,
                "is_original": 1,
            ],
            [
                "songname": "稻香",
                "singername": "周杰伦",
                "album": [],
                "timelength_320": 223_500,
                "is_original": 2,
            ],
            [
                "songname": "夜曲",
                "singername": "周杰伦",
                "timelength_high": 226_000,
                "is_original": 4,
            ],
            [
                "songname": "七里香",
                "singername": "周杰伦",
                "timelength_other": 299_000,
                "is_original": 99,
            ],
            [
                "songname": "无时长",
                "singername": "周杰伦",
            ],
        ])
        guard case .success(let candidates) = KugouRecognizeProtocol.parse(data) else {
            return XCTFail("应解析成功")
        }
        XCTAssertEqual(candidates.count, 5)
        XCTAssertEqual(candidates.map(\.rank), [0, 1, 2, 3, 4])
        XCTAssertTrue(candidates.allSatisfy { $0.channel == .kugou })

        let first = candidates[0]
        XCTAssertEqual(first.title, "晴天")
        XCTAssertEqual(first.artists, ["周杰伦", "费玉清"])
        XCTAssertEqual(first.artistLine, "周杰伦/费玉清")
        XCTAssertEqual(first.album, "叶惠美")
        XCTAssertEqual(first.duration, 269)
        XCTAssertEqual(first.originalMark, .original)

        let second = candidates[1]
        XCTAssertEqual(second.artists, ["周杰伦"])
        XCTAssertEqual(second.album, "")
        XCTAssertEqual(second.duration, 223.5)
        XCTAssertEqual(second.originalMark, .cover)

        XCTAssertEqual(candidates[2].duration, 226)
        XCTAssertEqual(candidates[2].originalMark, .variant)
        XCTAssertEqual(candidates[3].duration, 299)
        XCTAssertEqual(candidates[3].originalMark, .unknown)
        XCTAssertEqual(candidates[4].duration, 0)
        XCTAssertEqual(candidates[4].artists, ["周杰伦"])
        XCTAssertEqual(candidates[4].originalMark, .unknown)
    }

    func testKugouParseDedupesByTitleAndArtistKeepsDifferentSinger() {
        let data = kugouJSON([
            ["songname": "晴天", "singername": "周杰伦", "timelength_320": 269_000, "is_original": 1],
            ["songname": "晴天", "singername": "周杰伦", "timelength_320": 270_000, "is_original": 2],
            ["songname": "晴天", "singername": "林俊杰", "timelength_320": 250_000, "is_original": 2],
        ])
        guard case .success(let candidates) = KugouRecognizeProtocol.parse(data) else {
            return XCTFail("应解析成功")
        }
        XCTAssertEqual(candidates.count, 2)
        XCTAssertEqual(candidates.map(\.artistLine), ["周杰伦", "林俊杰"])
        XCTAssertEqual(candidates.map(\.rank), [0, 1])
        XCTAssertEqual(candidates[0].originalMark, .original, "保留首次出现的条目")
    }

    func testKugouParseCapsAtFiveAndSkipsBlankTitles() {
        var items: [[String: Any]] = [
            ["songname": "   ", "singername": "无名", "timelength_320": 100_000],
        ]
        for index in 0..<7 {
            items.append(["songname": "歌\(index)", "singername": "歌手", "timelength_320": 200_000 + index * 1000])
        }
        guard case .success(let candidates) = KugouRecognizeProtocol.parse(kugouJSON(items)) else {
            return XCTFail("应解析成功")
        }
        XCTAssertEqual(candidates.count, RecognizePolicies.candidateLimit)
        XCTAssertEqual(candidates.map(\.title), ["歌0", "歌1", "歌2", "歌3", "歌4"])
        XCTAssertEqual(candidates.map(\.rank), [0, 1, 2, 3, 4])
    }

    func testKugouParseEmptyDataAndErrorCodes() {
        // 空 data + error_code 0 → 成功空数组。
        if case .success(let empty) = KugouRecognizeProtocol.parse(kugouJSON([])) {
            XCTAssertTrue(empty.isEmpty)
        } else {
            XCTFail("空 data + error_code=0 应返回 []")
        }
        // 空 data + error_code != 0 → 失败（带错误码）。
        guard case .failure(let failure) = KugouRecognizeProtocol.parse(kugouJSON([], errorCode: 20010)) else {
            return XCTFail("空 data + error_code!=0 应失败")
        }
        XCTAssertEqual(failure, .unknown("kugou-error-code-20010"))
        // 缺 error_code → 视为 -1。
        let missingCode = Data("{\"data\":[]}".utf8)
        guard case .failure(let missing) = KugouRecognizeProtocol.parse(missingCode) else {
            return XCTFail("缺 error_code 应失败")
        }
        XCTAssertEqual(missing, .unknown("kugou-error-code--1"))
        // 空 body / 坏 JSON / 非对象 → decodeFailed。
        for bad in [Data(), Data("not json".utf8), Data("[1,2,3]".utf8)] {
            guard case .failure(let failure) = KugouRecognizeProtocol.parse(bad) else {
                return XCTFail("坏 JSON 应失败")
            }
            XCTAssertEqual(failure, .decodeFailed)
        }
        // 非空 data 但 error_code 非 0：仍按 data 解析（旧版口径）。
        let mixed = kugouJSON([["songname": "晴天", "singername": "周杰伦", "timelength_320": 269_000]],
                              errorCode: 1234)
        if case .success(let candidates) = KugouRecognizeProtocol.parse(mixed) {
            XCTAssertEqual(candidates.map(\.title), ["晴天"])
        } else {
            XCTFail("非空 data 应解析")
        }
    }

    // MARK: - 网易：表单 / 请求 / 解析

    func testNeteaseFormBodyOrderAndPercentEncoding() {
        let body = NeteaseRecognizeProtocol.formBody(fingerprint: "abc+/=", seconds: 12)
        XCTAssertEqual(body,
                       "sessionId=441df692-afea-4a54-8aff-f5f20fd34f12"
                       + "&algorithmCode=shazam_v2"
                       + "&duration=12"
                       + "&rawdata=abc%2B%2F%3D"
                       + "&times=2"
                       + "&decrypt=1")
        XCTAssertEqual(NeteaseRecognizeProtocol.sessionID, "441df692-afea-4a54-8aff-f5f20fd34f12")
        XCTAssertEqual(NeteaseRecognizeProtocol.origin,
                       "chrome-extension://pgphbbekcgpfaekhcbjamjjkegcclhhd")
        XCTAssertEqual(NeteaseRecognizeProtocol.endpoint,
                       "https://interface.music.163.com/api/music/audio/match")
        XCTAssertEqual(NeteaseRecognizeProtocol.formBody(fingerprint: "abc", seconds: 15),
                       NeteaseRecognizeProtocol.formBody(fingerprint: "abc", seconds: 12)
                           .replacingOccurrences(of: "duration=12", with: "duration=15"))
    }

    func testPercentEncodeMatchesLegacyUnreservedSet() {
        XCTAssertEqual(RecognizeParsingSupport.percentEncode("a b+c/d=e&f"), "a%20b%2Bc%2Fd%3De%26f")
        XCTAssertEqual(RecognizeParsingSupport.percentEncode("AZaz09-._~"), "AZaz09-._~")
        XCTAssertEqual(RecognizeParsingSupport.percentEncode("晴天"), "%E6%99%B4%E5%A4%A9")
    }

    func testNeteaseMakeRequestContainsMethodURLHeadersBody() {
        let request = NeteaseRecognizeProtocol.makeRequest(fingerprint: "QUJD+/=")
        XCTAssertEqual(request.method, .post)
        XCTAssertEqual(request.url.absoluteString, NeteaseRecognizeProtocol.endpoint)
        XCTAssertEqual(request.headers["User-Agent"], NeteaseRecognizeProtocol.chromeUserAgent)
        XCTAssertEqual(request.headers["Accept"], "application/json")
        XCTAssertEqual(request.headers["Origin"], NeteaseRecognizeProtocol.origin)
        XCTAssertEqual(request.headers["Content-Type"],
                       "application/x-www-form-urlencoded; charset=UTF-8")
        XCTAssertEqual(request.headers.count, 4)
        let expectedBody = NeteaseRecognizeProtocol.formBody(
            fingerprint: "QUJD+/=", seconds: RecognizePolicies.fingerprintWindowSeconds)
        XCTAssertEqual(request.body, Data(expectedBody.utf8))
        XCTAssertTrue(String(data: request.body ?? Data(), encoding: .utf8)?.contains("rawdata=QUJD%2B%2F%3D") ?? false)
    }

    private func neteaseJSON(code: Int = 200, data: [String: Any]? = nil) -> Data {
        var root: [String: Any] = ["code": code]
        if let data { root["data"] = data }
        return Data(try! JSONSerialization.data(withJSONObject: root)) // test-only helper
    }

    func testNeteaseParseNormalFieldsAndUnknownMark() {
        let payload: [String: Any] = [
            "noMatchReason": 0,
            "result": [
                [
                    "song": [
                        "name": " 晴天 ",
                        "artists": [["name": "周杰伦"], ["name": " 费玉清 "], ["name": ""]],
                        "album": ["name": " 叶惠美 "],
                        "duration": 269_000,
                    ],
                ],
                [
                    "song": [
                        "name": "稻香",
                        "artists": [["name": "周杰伦"]],
                        "duration": 223_500,
                    ],
                ],
            ],
        ]
        guard case .success(let candidates) = NeteaseRecognizeProtocol.parse(neteaseJSON(data: payload)) else {
            return XCTFail("应解析成功")
        }
        XCTAssertEqual(candidates.count, 2)
        XCTAssertEqual(candidates.map(\.rank), [0, 1])
        XCTAssertTrue(candidates.allSatisfy { $0.channel == .netease })
        XCTAssertTrue(candidates.allSatisfy { $0.originalMark == .unknown }, "网易无原唱证据 → mark 恒 unknown")

        let first = candidates[0]
        XCTAssertEqual(first.title, "晴天")
        XCTAssertEqual(first.artists, ["周杰伦", "费玉清"])
        XCTAssertEqual(first.artistLine, "周杰伦/费玉清")
        XCTAssertEqual(first.album, "叶惠美")
        XCTAssertEqual(first.duration, 269)

        let second = candidates[1]
        XCTAssertEqual(second.album, "")
        XCTAssertEqual(second.duration, 223.5)
    }

    func testNeteaseParseNoMatchReasonVariants() {
        let result: [[String: Any]] = [[
            "song": ["name": "晴天", "artists": [["name": "周杰伦"]], "duration": 269_000],
        ]]
        // noMatchReason 非空且 != "0" → []。
        for reason: Any in ["1", "no match", "2"] {
            let data = neteaseJSON(data: ["noMatchReason": reason, "result": result])
            guard case .success(let candidates) = NeteaseRecognizeProtocol.parse(data) else {
                return XCTFail("noMatchReason=\(reason) 应成功返回 []")
            }
            XCTAssertTrue(candidates.isEmpty, "noMatchReason=\(reason) → []")
        }
        // "0" / 0 / 缺失 → 正常解析。
        for payload: [String: Any] in [
            ["noMatchReason": "0", "result": result],
            ["noMatchReason": 0, "result": result],
            ["result": result],
        ] {
            guard case .success(let candidates) = NeteaseRecognizeProtocol.parse(neteaseJSON(data: payload)) else {
                return XCTFail("应解析成功")
            }
            XCTAssertEqual(candidates.count, 1)
        }
    }

    func testNeteaseParseErrorCodesAndBadJSON() {
        guard case .failure(let failure) = NeteaseRecognizeProtocol.parse(neteaseJSON(code: 400)) else {
            return XCTFail("code!=200 应失败")
        }
        XCTAssertEqual(failure, .unknown("netease-code-400"))
        guard case .failure(let missing) = NeteaseRecognizeProtocol.parse(Data("{\"data\":{}}".utf8)) else {
            return XCTFail("缺 code 应失败")
        }
        XCTAssertEqual(missing, .unknown("netease-code--1"))
        for bad in [Data(), Data("oops".utf8), Data("[]".utf8)] {
            guard case .failure(let failure) = NeteaseRecognizeProtocol.parse(bad) else {
                return XCTFail("坏 JSON 应失败")
            }
            XCTAssertEqual(failure, .decodeFailed)
        }
        // code 200 但无 data / 无 result → 空数组。
        if case .success(let empty) = NeteaseRecognizeProtocol.parse(neteaseJSON()) {
            XCTAssertTrue(empty.isEmpty)
        } else {
            XCTFail("无 data 应返回 []")
        }
        if case .success(let empty) = NeteaseRecognizeProtocol.parse(neteaseJSON(data: ["noMatchReason": 0])) {
            XCTAssertTrue(empty.isEmpty)
        } else {
            XCTFail("无 result 应返回 []")
        }
    }

    func testNeteaseParseDedupeCapAndBlankTitle() {
        var results: [[String: Any]] = []
        for index in 0..<7 {
            results.append(["song": ["name": "歌\(index)", "artists": [["name": "歌手"]], "duration": 200_000]])
        }
        // 重复：同 title + 同 artist → 去掉；同名不同歌手保留。
        results.append(["song": ["name": "歌0", "artists": [["name": "歌手"]], "duration": 201_000]])
        results.append(["song": ["name": "歌0", "artists": [["name": "另一歌手"]], "duration": 202_000]])
        // 空歌名跳过。
        results.append(["song": ["name": "   ", "artists": [["name": "歌手"]], "duration": 200_000]])
        guard case .success(let candidates) = NeteaseRecognizeProtocol.parse(
            neteaseJSON(data: ["result": results])) else {
            return XCTFail("应解析成功")
        }
        XCTAssertEqual(candidates.count, RecognizePolicies.candidateLimit)
        XCTAssertEqual(candidates.map(\.title), ["歌0", "歌1", "歌2", "歌3", "歌4"])
        XCTAssertEqual(candidates.map(\.rank), [0, 1, 2, 3, 4])
    }

    func testNeteaseParseSkipsEntriesWithoutSongOrTitle() {
        let payload: [String: Any] = [
            "result": [
                ["song": ["name": "晴天", "artists": [["name": "周杰伦"]], "duration": 269_000]],
                ["not_song": true],
                ["song": ["name": "无时长", "artists": "bad"]],
            ],
        ]
        guard case .success(let candidates) = NeteaseRecognizeProtocol.parse(neteaseJSON(data: payload)) else {
            return XCTFail("应解析成功")
        }
        XCTAssertEqual(candidates.map(\.title), ["晴天", "无时长"])
        XCTAssertEqual(candidates[1].artists, [])
        XCTAssertEqual(candidates[1].duration, 0)
    }

    // MARK: - FingerprintPCM

    func testFloat32Base64KnownByteVector() {
        // 采样 0, 32767, -32768, 16384（Int16 LE）→ Float32 LE /32768 → base64。
        let pcm = Data([0x00, 0x00, 0xFF, 0x7F, 0x00, 0x80, 0x00, 0x40])
        let encoded = FingerprintPCM.float32Base64(pcm16: pcm, sampleRate: 4, seconds: 1)
        XCTAssertEqual(encoded, "AAAAAAD+fz8AAIC/AAAAPw==")
        guard let encoded, let decoded = Data(base64Encoded: encoded) else {
            return XCTFail("应为合法 base64")
        }
        XCTAssertEqual(decoded.count, 16)
        XCTAssertEqual(Array(decoded), [0x00, 0x00, 0x00, 0x00,
                                        0x00, 0xFE, 0x7F, 0x3F,
                                        0x00, 0x00, 0x80, 0xBF,
                                        0x00, 0x00, 0x00, 0x3F])
        let floats = stride(from: 0, to: decoded.count, by: 4).map { offset -> Float in
            let bits = UInt32(decoded[decoded.startIndex + offset])
                | (UInt32(decoded[decoded.startIndex + offset + 1]) << 8)
                | (UInt32(decoded[decoded.startIndex + offset + 2]) << 16)
                | (UInt32(decoded[decoded.startIndex + offset + 3]) << 24)
            return Float(bitPattern: bits)
        }
        XCTAssertEqual(floats.count, 4)
        XCTAssertEqual(floats[0], 0, accuracy: 1e-9)
        XCTAssertEqual(floats[1], 32767.0 / 32768.0, accuracy: 1e-9)
        XCTAssertEqual(floats[2], -1.0, accuracy: 1e-9)
        XCTAssertEqual(floats[3], 0.5, accuracy: 1e-9)
    }

    func testFloat32Base64ReturnsNilUnderOneSecondOrInvalidParams() {
        XCTAssertNil(FingerprintPCM.float32Base64(pcm16: Data(repeating: 0, count: 15_999)))
        XCTAssertNil(FingerprintPCM.float32Base64(pcm16: Data(), sampleRate: 4, seconds: 1))
        XCTAssertNil(FingerprintPCM.float32Base64(pcm16: Data(repeating: 0, count: 8), sampleRate: 0))
        XCTAssertNil(FingerprintPCM.float32Base64(pcm16: Data(repeating: 0, count: 8), sampleRate: 4, seconds: 0))
        XCTAssertNil(FingerprintPCM.float32Base64(pcm16: Data(repeating: 0, count: 8), sampleRate: 4, seconds: -1))
        // 恰好 1 秒（8000 采样 × 2B = 16000B）→ 可编码，8000 个 0 浮点。
        guard let oneSecond = FingerprintPCM.float32Base64(pcm16: Data(repeating: 0, count: 16_000)),
              let decoded = Data(base64Encoded: oneSecond) else {
            return XCTFail("恰好 1 秒应可编码")
        }
        XCTAssertEqual(decoded.count, 16_000 * 2)
    }

    func testFloat32Base64TakesLastTwelveSeconds() {
        // 15 秒 ramp：第 i 个采样 = i % 32767；取最后 12 秒应从第 3*8000 = 24000 个采样开始。
        let sampleRate = 8_000
        let total = 15 * sampleRate
        var pcm = Data(capacity: total * 2)
        for index in 0..<total {
            let value = Int16(index % 32767)
            var bits = value.littleEndian
            withUnsafeBytes(of: &bits) { pcm.append(contentsOf: $0) }
        }
        guard let encoded = FingerprintPCM.float32Base64(pcm16: pcm),
              let decoded = Data(base64Encoded: encoded) else {
            return XCTFail("应可编码")
        }
        let expectedFloatCount = 12 * sampleRate
        XCTAssertEqual(decoded.count, expectedFloatCount * 4)
        let floats = stride(from: 0, to: decoded.count, by: 4).map { offset -> Float in
            let bits = UInt32(decoded[decoded.startIndex + offset])
                | (UInt32(decoded[decoded.startIndex + offset + 1]) << 8)
                | (UInt32(decoded[decoded.startIndex + offset + 2]) << 16)
                | (UInt32(decoded[decoded.startIndex + offset + 3]) << 24)
            return Float(bitPattern: bits)
        }
        XCTAssertEqual(floats.count, expectedFloatCount)
        let firstSample = 24000
        XCTAssertEqual(floats[0], Float(firstSample % 32767) / 32768, accuracy: 1e-7)
        XCTAssertEqual(floats[1], Float((firstSample + 1) % 32767) / 32768, accuracy: 1e-7)
        let lastSample = total - 1
        XCTAssertEqual(floats[expectedFloatCount - 1],
                       Float(lastSample % 32767) / 32768, accuracy: 1e-7)
    }

    func testFloat32Base64DropsOddTrailingByteAndHandlesSlice() {
        // 奇数尾字节被丢弃：16000B + 1B 仍编码 8000 个采样。
        let base = Data(repeating: 0, count: 16_000)
        var odd = base
        odd.append(0x7F)
        guard let encoded = FingerprintPCM.float32Base64(pcm16: odd),
              let decoded = Data(base64Encoded: encoded) else {
            return XCTFail("奇数尾字节应被丢弃")
        }
        XCTAssertEqual(decoded.count, 16_000 * 2)

        // 非零 startIndex 的 Data 切片：从切片起点读取。
        let raw = Data([0xAA, 0xBB] + [0x00, 0x00, 0xFF, 0x7F, 0x00, 0x80, 0x00, 0x40])
        let slice = raw[2...]
        XCTAssertEqual(FingerprintPCM.float32Base64(pcm16: slice, sampleRate: 4, seconds: 1),
                       "AAAAAAD+fz8AAIC/AAAAPw==")
    }
}
