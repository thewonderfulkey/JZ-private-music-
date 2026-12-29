import XCTest
@testable import JZCore

final class LyricsParsingTests: XCTestCase {
    func testLrcExpandsMultipleTimestampsIntoTwoLines() throws {
        let text = """
        [00:01.50]第一句
        [00:03.00]第二句
        [00:05.25][00:10.00]重复的一句
        [ar:周杰伦]
        """
        let document = try XCTUnwrap(LyricsParsing.lrc(text, source: .kuwo))
        XCTAssertEqual(document.lines.count, 4, "期望 4 行，实际 \(document.lines.count)")
        XCTAssertEqual(document.lines.map(\.startMs), [1_500, 3_000, 5_250, 10_000],
                       "实际时间轴：\(document.lines.map(\.startMs))")
        XCTAssertEqual(document.lines.filter { $0.text == "重复的一句" }.count, 2,
                       "多时间戳应展开成 2 行")
        XCTAssertFalse(document.hasWordLevel)
        XCTAssertEqual(document.source, .kuwo)
    }

    func testLrcFractionUsesMillisecondsWithRightPaddedDigits() throws {
        let text = """
        [00:01.5]半秒
        [00:01.05]五十毫秒
        [00:01.005]五毫秒
        """
        let document = try XCTUnwrap(LyricsParsing.lrc(text, source: .kuwo))
        XCTAssertEqual(document.lines.map(\.startMs), [1_005, 1_050, 1_500],
                       "实际时间轴：\(document.lines.map(\.startMs))")
    }

    func testLrcSortsOutOfOrderTimestamps() throws {
        let text = """
        [00:03.00]第三
        [00:01.00]第一
        [00:02.00]第二
        """
        let document = try XCTUnwrap(LyricsParsing.lrc(text, source: .kuwo))
        XCTAssertEqual(document.lines.map(\.text), ["第一", "第二", "第三"],
                       "实际顺序：\(document.lines.map(\.text))")
    }

    func testLrcPositiveOffsetMovesLinesEarlier() throws {
        let text = """
        [offset:+500]
        [00:01.00]第一句
        [00:02.00]第二句
        """
        let document = try XCTUnwrap(LyricsParsing.lrc(text, source: .kuwo))
        XCTAssertEqual(document.lines.map(\.startMs), [500, 1_500],
                       "offset +500 应把 1000/2000 提前到 500/1500，实际 \(document.lines.map(\.startMs))")
    }

    func testLrcNegativeOffsetMovesLinesLater() throws {
        let text = """
        [offset:-500]
        [00:01.00]第一句
        """
        let document = try XCTUnwrap(LyricsParsing.lrc(text, source: .kuwo))
        XCTAssertEqual(document.lines.first?.startMs, 1_500,
                       "offset -500 应把 1000 延后到 1500，实际 \(document.lines.first?.startMs ?? -1)")
    }

    func testLrcOffsetLargerThanTimestampClampsAtZero() throws {
        let text = """
        [offset:+3000]
        [00:01.00]第一句
        """
        let document = try XCTUnwrap(LyricsParsing.lrc(text, source: .kuwo))
        XCTAssertEqual(document.lines.first?.startMs, 0,
                       "1000 - 3000 应夹到 0，实际 \(document.lines.first?.startMs ?? -1)")
    }

    func testLrcSkipsMetadataEmptyAndPlaceholderOnlyLines() throws {
        let text = """
        [ti:晴天]
        [00:01.00]
        [00:02.00]\u{FFFD}
        [00:03.00]真正的歌词
        """
        let document = try XCTUnwrap(LyricsParsing.lrc(text, source: .kuwo))
        XCTAssertEqual(document.lines.count, 1, "期望 1 行，实际 \(document.lines.count)")
        XCTAssertEqual(document.lines.first?.text, "真正的歌词")
        XCTAssertEqual(document.lines.first?.startMs, 3_000)
    }

    func testLrcFoldsTraditionalChineseAndKeepsPunctuation() throws {
        let document = try XCTUnwrap(
            LyricsParsing.lrc("[00:01.00]廣東話，好", source: .kuwo)
        )
        XCTAssertEqual(document.lines.first?.text, "广东话，好",
                       "实际文本：\(document.lines.first?.text ?? "nil")")
    }

    func testLrcReturnsNilWhenThereIsNoTimestampedLine() {
        XCTAssertNil(LyricsParsing.lrc("[ti:晴天]\n只有元数据", source: .kuwo))
        XCTAssertNil(LyricsParsing.lrc("", source: .kuwo))
        XCTAssertNil(LyricsParsing.lrc("   \n  ", source: .kuwo))
    }

    func testRealKrcDecryptsToSixtyThreeLinesWithAbsoluteWordTimes() throws {
        let cipher = try XCTUnwrap(Data(base64Encoded: LyricsTestVectors.realKrcBase64),
                                   "真实 KRC base64 解不开")
        let plainData = try LyricsCrypto.krcDecrypt(cipher)
        let plain = try XCTUnwrap(String(data: plainData, encoding: .utf8),
                                  "真实 KRC 明文不是 UTF-8")
        XCTAssertGreaterThan(plain.count, 5_000, "真实 KRC 明文只有 \(plain.count) 字符")
        XCTAssertTrue(plain.contains(LyricsTestVectors.realKrcContains),
                      "真实 KRC 明文不含「\(LyricsTestVectors.realKrcContains)」")

        let document = try LyricsParsing.krc(cipher, source: .kugou)
        XCTAssertEqual(document.lines.count, 63, "期望 63 行，实际 \(document.lines.count)")
        XCTAssertGreaterThanOrEqual(document.lines.count, LyricsTestVectors.realKrcMinimumLines,
                                    "行数 \(document.lines.count) 低于夹具下限 \(LyricsTestVectors.realKrcMinimumLines)")

        let first = try XCTUnwrap(document.lines.first)
        XCTAssertEqual(first.text, "晴天 - 周杰伦 (Jay Chou)",
                       "首行文本：\(first.text)")
        XCTAssertEqual(first.startMs, 0, "首行时间：\(first.startMs)")
        XCTAssertEqual(first.words.count, 14, "首行逐字数量：\(first.words.count)")
        XCTAssertEqual(first.words.first?.text, "晴", "首词：\(first.words.first?.text ?? "nil")")
        XCTAssertEqual(first.words.first?.startMs, first.startMs,
                       "首词应等于行首绝对时间 \(first.startMs)，实际 \(first.words.first?.startMs ?? -1)")
        XCTAssertEqual(first.words[1].startMs, first.startMs + 160,
                       "第二个词应为行首 + 160，实际 \(first.words[1].startMs)")
        XCTAssertEqual(document.lines.map(\.startMs), document.lines.map(\.startMs).sorted(),
                       "行时间未按升序排列")

        for line in document.lines where line.hasWordLevel {
            XCTAssertEqual(line.words.map(\.text).joined(), line.text,
                           "\(line.startMs)ms 行逐字拼接与整行不一致")
        }
    }

    func testSyntheticKrcConvertsRelativeWordTimesToAbsolute() throws {
        let cipher = try XCTUnwrap(Data(base64Encoded: LyricsTestVectors.synthKrcBase64))
        let document = try LyricsParsing.krc(cipher, source: .kugou)
        XCTAssertEqual(document.lines.count, LyricsTestVectors.synthKrcExpectedLines,
                       "期望 \(LyricsTestVectors.synthKrcExpectedLines) 行，实际 \(document.lines.count)")
        let first = try XCTUnwrap(document.lines.first)
        XCTAssertEqual(first.text, LyricsTestVectors.synthKrcExpectedFirstText)
        XCTAssertEqual(first.startMs, LyricsTestVectors.synthKrcExpectedFirstTimeMs)
        XCTAssertEqual(first.words.count, LyricsTestVectors.synthKrcExpectedFirstWords,
                       "首行词数：\(first.words.count)")
        XCTAssertEqual(first.words.map(\.startMs), [0, 600, 900],
                       "首行词时间：\(first.words.map(\.startMs))")
        XCTAssertEqual(first.words.map(\.text), ["晴天", " - ", "周杰伦"])
        let second = try XCTUnwrap(document.lines.dropFirst().first)
        XCTAssertEqual(second.words.first?.startMs, second.startMs,
                       "第二行首词应换算成 \(second.startMs)，实际 \(second.words.first?.startMs ?? -1)")
        XCTAssertEqual(document.source, .kugou)
        XCTAssertNil(document.declaredDuration)
    }

    func testKrcWithoutWordTagsFallsBackToWholeLine() throws {
        let cipher = try XCTUnwrap(Data(base64Encoded: LyricsTestVectors.taglessKrcBase64))
        let document = try LyricsParsing.krc(cipher, source: .kugou)
        XCTAssertEqual(document.lines.count, 2, "期望 2 行，实际 \(document.lines.count)")
        XCTAssertEqual(document.lines.map(\.text), ["纯文本没有逐字", "第二行"],
                       "实际文本：\(document.lines.map(\.text))")
        XCTAssertFalse(document.hasWordLevel, "降级后的行不应带逐字时间")
    }

    func testKrcRejectsCipherShorterThanHeader() {
        XCTAssertThrowsError(try LyricsParsing.krc(Data([0x6B, 0x72, 0x63]), source: .kugou)) {
            XCTAssertEqual($0 as? AppFailure, .decodeFailed)
        }
    }

    func testKrcRejectsCorruptedCipherPayload() throws {
        let cipher = try XCTUnwrap(Data(base64Encoded: LyricsTestVectors.synthKrcBase64))
        var corrupted = [UInt8](cipher)
        corrupted[30] ^= 0xFF
        XCTAssertThrowsError(try LyricsParsing.krc(Data(corrupted), source: .kugou)) {
            XCTAssertEqual($0 as? AppFailure, .decodeFailed)
        }
    }

    func testSyntheticQrcParsesEightLinesWithWordTimes() throws {
        let document = try LyricsParsing.qrc(LyricsTestVectors.synthQrcHex, source: .qq)
        XCTAssertEqual(document.lines.count, LyricsTestVectors.synthQrcExpectedLines,
                       "期望 \(LyricsTestVectors.synthQrcExpectedLines) 行，实际 \(document.lines.count)")
        let first = try XCTUnwrap(document.lines.first)
        XCTAssertEqual(first.text, LyricsTestVectors.synthQrcExpectedFirstText)
        XCTAssertEqual(first.startMs, LyricsTestVectors.synthQrcExpectedFirstTimeMs)
        XCTAssertEqual(first.words.count, LyricsTestVectors.synthQrcExpectedFirstWords,
                       "首行词数：\(first.words.count)")
        XCTAssertEqual(first.words.map(\.startMs), [0, 600, 900],
                       "首行词时间：\(first.words.map(\.startMs))")
        XCTAssertEqual(first.words[1].text, " - ", "中间词应保留空格：\(first.words[1].text)")
        XCTAssertEqual(first.words.map(\.text).joined(), first.text)
        XCTAssertTrue(document.hasWordLevel)
    }

    func testQrcWordEarlierThanLineStartIsTreatedAsRelative() throws {
        let hex = try encryptedQrc(LyricsTestVectors.qrcRelativeCompressedHex)
        let document = try LyricsParsing.qrc(hex, source: .qq)
        XCTAssertEqual(document.lines.count, 2, "期望 2 行，实际 \(document.lines.count)")
        let relative = document.lines[0]
        XCTAssertEqual(relative.startMs, 1_000)
        XCTAssertEqual(relative.text, "晴天 - 周杰伦")
        XCTAssertEqual(relative.words.map(\.startMs), [1_200, 1_600, 1_800],
                       "首词 200 < 行首 1000 时应按行内相对换算，实际 \(relative.words.map(\.startMs))")
        let absolute = document.lines[1]
        XCTAssertEqual(absolute.startMs, 5_000)
        XCTAssertEqual(absolute.words.map(\.startMs), [5_000, 5_500],
                       "首词 5000 不早于行首 5000 时应按绝对时间，实际 \(absolute.words.map(\.startMs))")
    }

    func testQrcWithoutWordTagsFallsBackToWholeLine() throws {
        let hex = try encryptedQrc(LyricsTestVectors.qrcFallbackCompressedHex)
        let document = try LyricsParsing.qrc(hex, source: .qq)
        XCTAssertEqual(document.lines.map(\.text), ["纯文本没有逐字", "第二行"],
                       "实际文本：\(document.lines.map(\.text))")
        XCTAssertFalse(document.hasWordLevel)
        XCTAssertEqual(document.lines.map(\.startMs), [1_000, 2_000])
    }

    func testQrcRejectsInvalidHex() {
        for hex in ["", "zz", "abc"] {
            XCTAssertThrowsError(try LyricsParsing.qrc(hex, source: .qq)) {
                XCTAssertEqual($0 as? AppFailure, .decodeFailed, "非法 hex「\(hex)」应报 decodeFailed")
            }
        }
    }

    func testQrcRejectsCipherTextThatDecryptsToGarbage() {
        XCTAssertThrowsError(try LyricsParsing.qrc("0011223344556677", source: .qq)) {
            XCTAssertEqual($0 as? AppFailure, .decodeFailed)
        }
    }

    func testCleanArtistKeepsOnlyTheFirstOfMultipleArtists() {
        XCTAssertEqual(LyricsCleaning.cleanArtist("A20 LITE/A20"), "A20 LITE")
        XCTAssertEqual(LyricsCleaning.cleanArtist("谭晶、陈奕迅"), "谭晶")
        XCTAssertEqual(LyricsCleaning.cleanArtist("周杰伦，费玉清"), "周杰伦")
        XCTAssertEqual(LyricsCleaning.cleanArtist(" 周杰伦 "), "周杰伦")
        XCTAssertEqual(LyricsCleaning.cleanArtist(""), "")
    }

    func testCorruptedTextNeedsBothChineseAndPlaceholder() {
        XCTAssertFalse(LyricsCleaning.isCorrupted("故事的小黄花"))
        XCTAssertFalse(LyricsCleaning.isCorrupted("廣東話的歌詞"))
        XCTAssertFalse(LyricsCleaning.isCorrupted("hello?"))
        XCTAssertTrue(LyricsCleaning.isCorrupted("?? 晴天"))
        XCTAssertTrue(LyricsCleaning.isCorrupted("晴天\u{FFFD}"))
        XCTAssertTrue(LyricsCleaning.isCorrupted("晴天\u{25A0}"))
        XCTAssertTrue(LyricsCleaning.isCorrupted("   "))
    }

    func testCleanLineFoldsTraditionalStripsControlAndPlaceholders() {
        XCTAssertEqual(LyricsCleaning.cleanLine("廣東話"), "广东话")
        XCTAssertEqual(LyricsCleaning.cleanLine("晴\u{FFFD}天"), "晴天")
        XCTAssertEqual(LyricsCleaning.cleanLine("晴\u{0007}天"), "晴天")
        XCTAssertEqual(LyricsCleaning.cleanLine("故事的小黄花，"), "故事的小黄花，")
    }

    func testCleanLineDropsKrcFragmentLines() {
        XCTAssertEqual(LyricsCleaning.cleanLine("<1,2,3>"), "")
        XCTAssertEqual(LyricsCleaning.cleanLine("歌词<1,2,3>词"), "")
    }

    func testCleanLineRemovesQuestionMarksEverywhere() {
        XCTAssertEqual(LyricsCleaning.cleanLine("晴天?"), "晴天")
        XCTAssertEqual(LyricsCleaning.cleanLine("晴天？"), "晴天")
        XCTAssertEqual(LyricsCleaning.cleanLine("hello?"), "hello")
        XCTAssertEqual(LyricsCleaning.cleanLine("?? 晴天"), "晴天")
    }

    func testSanitizeDropsEmptyLinesAndSortsByStartTime() {
        let document = LyricsDocument(lines: [
            LyricLine(startMs: 3_000, text: "第三"),
            LyricLine(startMs: 1_000, text: "第一"),
            LyricLine(startMs: 2_000, text: "   "),
            LyricLine(startMs: 1_500, text: "\u{FFFD}"),
        ], source: .kuwo)
        let sanitized = LyricsCleaning.sanitize(document)
        XCTAssertEqual(sanitized.lines.map(\.text), ["第一", "第三"],
                       "实际文本：\(sanitized.lines.map(\.text))")
        XCTAssertEqual(sanitized.lines.map(\.startMs), [1_000, 3_000],
                       "实际时间轴：\(sanitized.lines.map(\.startMs))")
    }

    func testSanitizeRebuildsLineTextSoWordJoinAlwaysMatches() {
        let document = LyricsDocument(lines: [
            LyricLine(startMs: 1_000, text: "這行是舊文本", words: [
                LyricWord(text: "廣", startMs: 1_000, durationMs: 100),
                LyricWord(text: "東", startMs: 1_100, durationMs: 100),
                LyricWord(text: "話", startMs: 1_200, durationMs: 100),
            ]),
            LyricLine(startMs: 2_000, text: "旧", words: [
                LyricWord(text: "晴\u{FFFD}", startMs: 2_000, durationMs: 100),
                LyricWord(text: "天?", startMs: 2_100, durationMs: 100),
            ]),
            LyricLine(startMs: 3_000, text: "只剩坏字", words: [
                LyricWord(text: "\u{FFFD}", startMs: 3_000, durationMs: 100),
            ]),
            LyricLine(startMs: 4_000, text: "带尖括号", words: [
                LyricWord(text: "a<b", startMs: 4_000, durationMs: 100),
            ]),
        ], source: .kugou)
        let sanitized = LyricsCleaning.sanitize(document)
        XCTAssertEqual(sanitized.lines.count, 2,
                       "只剩坏字的行和带尖括号的行都应丢弃，实际 \(sanitized.lines.count) 行")
        XCTAssertEqual(sanitized.lines[0].text, "广东话")
        XCTAssertEqual(sanitized.lines[0].words.map(\.text), ["广", "东", "话"])
        XCTAssertEqual(sanitized.lines[1].text, "晴天")
        XCTAssertEqual(sanitized.lines[1].words.map(\.text), ["晴", "天"])
        for line in sanitized.lines where line.hasWordLevel {
            XCTAssertEqual(line.words.map(\.text).joined(), line.text,
                           "\(line.startMs)ms 行逐字拼接与整行不一致：\(line.words.map(\.text).joined()) != \(line.text)")
        }
    }

    func testSanitizePreservesSourceAlignmentAndDeclaredDuration() {
        let alignment = AlignmentInfo(sourceDuration: 200, audioDuration: 210, ratio: 1.05)
        let document = LyricsDocument(lines: [
            LyricLine(startMs: 0, text: "廣東話"),
        ], source: .netease, alignment: alignment, declaredDuration: 200)
        let sanitized = LyricsCleaning.sanitize(document)
        XCTAssertEqual(sanitized.source, .netease)
        XCTAssertEqual(sanitized.alignment, alignment)
        XCTAssertEqual(sanitized.declaredDuration, 200)
        XCTAssertEqual(sanitized.lines.first?.text, "广东话")
    }

    func testTripleDESMatchesAllReferenceVectorsInBothDirections() throws {
        let key = Data(Array(LyricsTestVectors.qrcKey.utf8))
        for (index, vector) in LyricsTestVectors.desVectors.enumerated() {
            let plain = Data(LyricsTestVectors.hexBytes(vector.plain))
            let cipher = Data(LyricsTestVectors.hexBytes(vector.cipher))
            let encrypted = try LyricsCrypto.tripleDESEncrypt(plain, key: key)
            XCTAssertEqual(LyricsTestVectors.hexString([UInt8](encrypted)), vector.cipher,
                           "向量 \(index + 1) 加密不一致：\(LyricsTestVectors.hexString([UInt8](encrypted)))")
            let decrypted = try LyricsCrypto.tripleDESDecrypt(cipher, key: key)
            XCTAssertEqual(LyricsTestVectors.hexString([UInt8](decrypted)), vector.plain,
                           "向量 \(index + 1) 解密不一致：\(LyricsTestVectors.hexString([UInt8](decrypted)))")
        }
    }

    func testTripleDESRejectsWrongKeyLengthAndPartialBlock() {
        let key = Data(Array(LyricsTestVectors.qrcKey.utf8))
        XCTAssertThrowsError(try LyricsCrypto.tripleDESDecrypt(Data(repeating: 0, count: 8),
                                                               key: Data(repeating: 0, count: 16))) {
            XCTAssertEqual($0 as? AppFailure, .decodeFailed)
        }
        XCTAssertThrowsError(try LyricsCrypto.tripleDESDecrypt(Data(repeating: 0, count: 7),
                                                               key: key)) {
            XCTAssertEqual($0 as? AppFailure, .decodeFailed)
        }
    }

    private func encryptedQrc(_ compressedHex: String) throws -> String {
        var bytes = LyricsTestVectors.hexBytes(compressedHex)
        while bytes.count % LyricsPolicies.tripleDESBlockBytes != 0 {
            bytes.append(0)
        }
        let key = Data(Array(LyricsTestVectors.qrcKey.utf8))
        let cipher = try LyricsCrypto.tripleDESEncrypt(Data(bytes), key: key)
        return LyricsTestVectors.hexString([UInt8](cipher))
    }

    func testLrcTextRendersDocumentAndRoundTripsLineTimes() throws {
        let document = LyricsDocument(lines: [
            LyricLine(startMs: 61_230, text: "第二句"),
            LyricLine(startMs: 1_500, text: "第一句"),
        ], source: .kugou)
        let text = LyricsParsing.lrcText(document)
        XCTAssertEqual(text, "[00:01.50]第一句\n[01:01.23]第二句")
        let parsed = try XCTUnwrap(LyricsParsing.lrc(text, source: .local))
        XCTAssertEqual(parsed.lines.map(\.startMs), [1_500, 61_230])
        XCTAssertEqual(parsed.lines.map(\.text), ["第一句", "第二句"])
    }
}
