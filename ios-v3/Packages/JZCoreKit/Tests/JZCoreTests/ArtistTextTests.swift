import XCTest
@testable import JZCore

final class ArtistTextTests: XCTestCase {
    // MARK: - split(rawJoined:)

    func testSplitRawJoinedCollapsesSlashRunsAndKeepsLegacyAmpersandSplitting() {
        XCTAssertEqual(ArtistText.split(rawJoined: "A//B"), ["A", "B"])
        XCTAssertEqual(ArtistText.split(rawJoined: "A///B"), ["A", "B"])
        XCTAssertEqual(ArtistText.split(rawJoined: "A / / B"), ["A", "B"])
        XCTAssertEqual(ArtistText.split(rawJoined: "A／／B"), ["A", "B"])
        XCTAssertEqual(ArtistText.split(rawJoined: "//A//"), ["A"])
        XCTAssertEqual(ArtistText.split(rawJoined: "A&B"), ["A", "B"])
        XCTAssertEqual(ArtistText.split(rawJoined: "Simon & Garfunkel"), ["Simon", "Garfunkel"],
                       "原始 joined 串保留既有 & 分词口径")
    }

    func testSplitRawJoinedHandlesAllSeparatorsAndEmptyInput() {
        XCTAssertEqual(
            ArtistText.split(rawJoined: " 周杰伦 / 费玉清 ; 方文山 | A、B，C；D,E "),
            ["周杰伦", "费玉清", "方文山", "A", "B", "C", "D", "E"])
        XCTAssertEqual(ArtistText.split(rawJoined: ""), [])
        XCTAssertEqual(ArtistText.split(rawJoined: " /// // "), [])
        XCTAssertEqual(ArtistText.split(rawJoined: "&nbsp;"), [])
        XCTAssertEqual(ArtistText.split(rawJoined: "A&amp;B"), ["A", "B"],
                       "实体解码后仍按 & 分词")
    }

    func testSplitRawJoinedDecodesUnicodeEscapes() {
        XCTAssertEqual(ArtistText.split(rawJoined: "A\\u002FB"), ["A", "B"])
        XCTAssertEqual(ArtistText.split(rawJoined: "A\\u0026B"), ["A", "B"])
    }

    func testDecodeUnicodeEscapesConsumesNestedBackslashLayers() {
        // 酷我真实夹具：上游 parseDictionary 折掉一层 JSON 后剩 `\\u0026`（两个反斜杠）。
        // 旧实现只吃单层反斜杠，会残留 `\`，与显示层 `/` 拼成 `\/`（看起来是 V 形）。
        XCTAssertEqual(ArtistText.decodeUnicodeEscapes(#"林俊杰\\u0026周杰伦"#),
                       "林俊杰&周杰伦")
        XCTAssertEqual(ArtistText.decodeUnicodeEscapes(#"林俊杰\\\\u0026周杰伦"#),
                       "林俊杰&周杰伦", "四层反斜杠同样全部消费，不残留")
        XCTAssertEqual(ArtistText.decodeUnicodeEscapes(#"A\\uD83D\\uDE00B"#), "A😀B",
                       "多重转义的代理对仍要合并成同一个字符")
        XCTAssertEqual(ArtistText.split(rawJoined: #"林俊杰\\u0026周杰伦"#),
                       ["林俊杰", "周杰伦"])
        let track = DisplayedTrack(id: TrackID(platform: "kuwo", raw: "1"), title: "t",
                                   artists: ArtistText.split(rawJoined: #"林俊杰\\u0026周杰伦"#),
                                   album: "", duration: 0, coverURL: nil, platform: .kuwo)
        XCTAssertEqual(track.artistLine, "林俊杰/周杰伦")
        XCTAssertFalse(track.artistLine.contains("\\"), "不得残留反斜杠")
        XCTAssertFalse(track.artistLine.contains("∨"), "不得出现 V 形字符")
    }

    // MARK: - sanitize

    func testSanitizeFoldsSlashRunsAndTrimsEdges() {
        XCTAssertEqual(ArtistText.sanitize("A//B"), "A/B")
        XCTAssertEqual(ArtistText.sanitize("A///B"), "A/B")
        XCTAssertEqual(ArtistText.sanitize("A / / B"), "A/B")
        XCTAssertEqual(ArtistText.sanitize("A／／B"), "A/B")
        XCTAssertEqual(ArtistText.sanitize("//A//"), "A")
        XCTAssertEqual(ArtistText.sanitize("  / A / B /  "), "A/B")
        XCTAssertEqual(ArtistText.sanitize("///"), "")
        XCTAssertEqual(ArtistText.sanitize(""), "")
        XCTAssertEqual(ArtistText.sanitize("周杰伦;费玉清"), "周杰伦;费玉清",
                       "sanitize 只处理斜杠类；来源展示串的其它分隔符保留原文口径")
        XCTAssertEqual(ArtistText.sanitize("A, B"), "A, B", "B 站榜单 singer 的逗号原串必须保留")
    }

    func testSanitizeKeepsAmpersandNamesIntact() {
        XCTAssertEqual(ArtistText.sanitize("A&B"), "A&B")
        XCTAssertEqual(ArtistText.sanitize("Simon & Garfunkel"), "Simon & Garfunkel")
        XCTAssertEqual(ArtistText.sanitize("A&amp;B"), "A&B")
    }

    // MARK: - sanitizedArray

    func testSanitizedArraySplitsSlashOnlyAndFlattens() {
        XCTAssertEqual(ArtistText.sanitizedArray(["A//B", "C"]), ["A", "B", "C"])
        XCTAssertEqual(ArtistText.sanitizedArray(["A///B"]), ["A", "B"])
        XCTAssertEqual(ArtistText.sanitizedArray(["A / / B"]), ["A", "B"])
        XCTAssertEqual(ArtistText.sanitizedArray(["A／／B"]), ["A", "B"])
        XCTAssertEqual(ArtistText.sanitizedArray(["//A//"]), ["A"])
        XCTAssertEqual(ArtistText.sanitizedArray(["A&B"]), ["A&B"], "数组元素不按 & 拆")
        XCTAssertEqual(ArtistText.sanitizedArray(["Simon & Garfunkel"]), ["Simon & Garfunkel"])
        XCTAssertEqual(ArtistText.sanitizedArray(["", "  ", "///"]), [])
        XCTAssertEqual(ArtistText.sanitizedArray(["A//", "//B"]), ["A", "B"])
        XCTAssertEqual(ArtistText.sanitizedArray(["A&amp;B"]), ["A&B"])
        XCTAssertEqual(ArtistText.sanitizedArray(["周杰伦;费玉清"]), ["周杰伦", "费玉清"],
                       "数组元素中的分号也拆（同源返回的合唱歌手常见）")
        XCTAssertEqual(ArtistText.sanitizedArray(["A、B，C；D|E"]), ["A", "B", "C", "D", "E"])
    }

    func testSanitizedArrayKeepsCleanArtistsUnchanged() {
        let clean = ["周杰伦", "费玉清", "G.E.M. 邓紫棋", "Simon & Garfunkel", "Jay Chou", "A-Kid"]
        XCTAssertEqual(ArtistText.sanitizedArray(clean), clean)
    }

    func testDisplayedTrackArtistLineNeverContainsDoubleSlash() {
        let candidates = [
            ArtistText.split(rawJoined: "A//B"),
            ArtistText.sanitizedArray(["A//B", "C"]),
            ArtistText.sanitizedArray(["Simon & Garfunkel"]),
            [ArtistText.sanitize("//A//B//")],
        ]
        for artists in candidates {
            let track = DisplayedTrack(id: TrackID(platform: "kuwo", raw: "1"), title: "t",
                                       artists: artists, album: "", duration: 0,
                                       coverURL: nil, platform: .kuwo)
            XCTAssertFalse(track.artistLine.contains("//"), "artistLine=\(track.artistLine)")
        }
    }
}
