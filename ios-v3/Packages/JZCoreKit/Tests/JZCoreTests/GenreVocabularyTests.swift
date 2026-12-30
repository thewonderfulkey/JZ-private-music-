import XCTest
@testable import JZCore

final class GenreVocabularyTests: XCTestCase {
    func testCanonicalAndAliasesNormalize() {
        XCTAssertEqual(GenreVocabulary.normalize(["Rock", " 蓝调 ", "Pop/Rock"]),
                       ["摇滚", "蓝调", "流行"])
        XCTAssertEqual(GenreVocabulary.normalize(["R&B", "节奏布鲁斯", "rnb"]), ["R&B"])
        XCTAssertEqual(GenreVocabulary.normalize(["中国风", "说唱", "原声带"]),
                       ["国风", "嘻哈", "OST"])
        XCTAssertEqual(GenreVocabulary.normalize(["Blues"]), ["蓝调"])
        XCTAssertEqual(GenreVocabulary.normalize(["Classical"]), ["古典"])
    }

    func testUnknownDroppedAndNeverGuessed() {
        XCTAssertEqual(GenreVocabulary.normalize(["Polka", "Vocal", "Unknown", ""]), [])
        XCTAssertEqual(GenreVocabulary.normalize(["Rock", "NotAGenre"]), ["摇滚"])
        XCTAssertEqual(GenreVocabulary.normalize([]), [])
    }

    func testID3NumericCodesMapToControlledGenres() {
        XCTAssertEqual(GenreVocabulary.normalize(["(17)"]), ["摇滚"])
        XCTAssertEqual(GenreVocabulary.normalize(["17"]), ["摇滚"])
        XCTAssertEqual(GenreVocabulary.normalize(["(13)Pop"]), ["流行"])
        XCTAssertEqual(GenreVocabulary.normalize(["(14)"]), ["R&B"])
        XCTAssertEqual(GenreVocabulary.normalize(["(24)"]), ["OST"])
        XCTAssertEqual(GenreVocabulary.normalize(["999"]), [])
        XCTAssertEqual(GenreVocabulary.normalize(["17Rock"]), [])
    }

    func testCapThreeAndDedupe() {
        // 曲风类上限 3（T82 词表扩容后仍保持单类限额）。
        XCTAssertEqual(GenreVocabulary.normalize(["Rock", "Pop", "Jazz", "Blues"]),
                       ["摇滚", "流行", "爵士"])
        XCTAssertEqual(GenreVocabulary.normalize(["Rock", "摇滚", "rock & roll"]), ["摇滚"])
        // T82 词表扩容：Classic Rock 落进子类「经典摇滚」，不再是笼统的「摇滚」。
        XCTAssertEqual(GenreVocabulary.normalize(["Classic Rock", "Classic Rock"]), ["经典摇滚"])
    }

    func testDisplayShowsUnknownWithoutGuessing() {
        XCTAssertEqual(GenreVocabulary.display([]), ["未分类"])
        XCTAssertEqual(GenreVocabulary.display(["摇滚"]), ["摇滚"])
        XCTAssertEqual(GenreVocabulary.display(["摇滚", "流行", "爵士", "华语", "2000年代",
                                                "治愈", "放松", "钢琴", "额外"]),
                       ["摇滚", "流行", "爵士", "华语", "2000年代", "治愈", "放松", "钢琴"])
        XCTAssertFalse(GenreVocabulary.canonicalTags.contains(GenreVocabulary.unknown))
    }

    func testFiveCategoriesAndPerCategoryCaps() {
        let normalized = GenreVocabulary.normalize([
            "Rock", "Pop", "Jazz", "Mandopop",         // 曲风第 4 个应被丢弃
            "Mandarin", "English",                     // 语言最多 1
            "2000s", "1990s",                          // 年代最多 1
            "happy", "chill", "calm",                  // 情绪最多 2
            "piano", "guitar",                         // 乐器最多 1
        ])
        XCTAssertEqual(normalized, ["摇滚", "流行", "爵士", "华语", "2000年代",
                                    "快乐", "放松", "钢琴"])
        XCTAssertEqual(GenreVocabulary.category(of: "摇滚"), .genre)
        XCTAssertEqual(GenreVocabulary.category(of: "华语"), .language)
        XCTAssertEqual(GenreVocabulary.category(of: "2000年代"), .era)
        XCTAssertEqual(GenreVocabulary.category(of: "放松"), .mood)
        XCTAssertEqual(GenreVocabulary.category(of: "钢琴"), .instrument)
        XCTAssertEqual(GenreVocabulary.family(of: "华语流行"), "流行")
        XCTAssertEqual(GenreVocabulary.family(of: "华语"), nil)
        XCTAssertEqual(GenreVocabulary.terms(in: .instrument).map(\.name).contains("钢琴"), true)
    }

    func testTraditionalChineseAndLocalizedLabelsFold() {
        // iTunes 繁体/本地化流派名与中文别名都能落进受控词表。
        XCTAssertEqual(GenreVocabulary.normalize(["華語流行樂"]), ["华语流行"])
        XCTAssertEqual(GenreVocabulary.normalize(["華語"]), ["华语"])
        XCTAssertEqual(GenreVocabulary.normalize(["流行乐", "摇滚乐"]), ["流行", "摇滚"])
        XCTAssertEqual(GenreVocabulary.normalize(["Pop Rock"]), ["流行摇滚"])
    }

    func testDecadeAndYearParsing() {
        XCTAssertEqual(GenreVocabulary.decadeName(for: 1950), "1950年代")
        XCTAssertEqual(GenreVocabulary.decadeName(for: 2003), "2000年代")
        XCTAssertEqual(GenreVocabulary.decadeName(for: 2029), "2020年代")
        XCTAssertNil(GenreVocabulary.decadeName(for: 1949))
        XCTAssertNil(GenreVocabulary.decadeName(for: 2030))
        XCTAssertEqual(GenreVocabulary.year(in: "2003/7/31 7:00:00"), 2003)
        XCTAssertEqual(GenreVocabulary.year(in: "2023-05-01T00:00:00Z"), 2023)
        XCTAssertEqual(GenreVocabulary.year(in: "2003"), 2003)
        XCTAssertNil(GenreVocabulary.year(in: "20"))
        XCTAssertNil(GenreVocabulary.year(in: "未知"))
        XCTAssertNil(GenreVocabulary.year(in: "abcd-01-01"))
    }

    func testSelectionRulesAndQuotaText() {
        var selected: [String] = []
        selected = GenreVocabulary.toggling("摇滚", in: selected)
        selected = GenreVocabulary.toggling("流行", in: selected)
        selected = GenreVocabulary.toggling("爵士", in: selected)
        XCTAssertFalse(GenreVocabulary.canAdd("民谣", to: selected), "曲风类已达 3 个上限")
        XCTAssertTrue(GenreVocabulary.canAdd("华语", to: selected))
        selected = GenreVocabulary.toggling("华语", in: selected)
        selected = GenreVocabulary.toggling("摇滚", in: selected)
        XCTAssertEqual(selected, ["流行", "爵士", "华语"])
        XCTAssertTrue(GenreVocabulary.canAdd("摇滚", to: selected))
        XCTAssertFalse(GenreVocabulary.canAdd("不存在的标签", to: selected))
        XCTAssertTrue(GenreVocabulary.quotaDescription.contains("曲风/流派≤3"))
        XCTAssertTrue(GenreVocabulary.quotaDescription.contains("乐器≤1"))
    }

    func testGroupedKeepsCategoryOrder() {
        let groups = GenreVocabulary.grouped(["钢琴", "华语", "摇滚", "2000年代", "放松", "治愈"])
        XCTAssertEqual(groups.map(\.category), [.genre, .language, .era, .mood, .instrument])
        XCTAssertEqual(groups.first { $0.category == .mood }?.tags, ["放松", "治愈"])
    }

    // MARK: - T84 平台自带标签映射

    func testQQGenreAndLanguageCodesMapOnlyKnownValues() {
        XCTAssertEqual(GenreVocabulary.qqGenre(1), "流行")
        XCTAssertEqual(GenreVocabulary.qqGenre(3), "爵士")
        XCTAssertEqual(GenreVocabulary.qqGenre(36), "摇滚")
        XCTAssertEqual(GenreVocabulary.qqGenre(34), "嘻哈")
        XCTAssertEqual(GenreVocabulary.qqGenre(22), "电子")
        XCTAssertEqual(GenreVocabulary.qqGenre(37), "OST")
        XCTAssertNil(GenreVocabulary.qqGenre(0), "0=未知不猜")
        XCTAssertNil(GenreVocabulary.qqGenre(12), "Other 不硬映射")
        XCTAssertNil(GenreVocabulary.qqGenre(999))
        XCTAssertEqual(GenreVocabulary.qqLanguage(0), "国语")
        XCTAssertEqual(GenreVocabulary.qqLanguage(1), "粤语")
        XCTAssertEqual(GenreVocabulary.qqLanguage(3), "日语")
        XCTAssertEqual(GenreVocabulary.qqLanguage(4), "韩语")
        XCTAssertEqual(GenreVocabulary.qqLanguage(5), "英语")
        XCTAssertEqual(GenreVocabulary.qqLanguage(9), "纯音乐")
        XCTAssertNil(GenreVocabulary.qqLanguage(99))
    }

    func testKugouLanguageAndEpochYearAndCoreCoverage() {
        XCTAssertEqual(GenreVocabulary.kugouLanguage("国语"), "华语")
        XCTAssertEqual(GenreVocabulary.kugouLanguage("纯音乐"), "纯音乐")
        XCTAssertNil(GenreVocabulary.kugouLanguage("未知语种"))
        XCTAssertEqual(GenreVocabulary.year(epochMilliseconds: 1_059_580_800_000), 2003)
        XCTAssertNil(GenreVocabulary.year(epochMilliseconds: 0))
        XCTAssertFalse(GenreVocabulary.hasCoreCoverage(["流行"]))
        XCTAssertFalse(GenreVocabulary.hasCoreCoverage(["流行", "2000年代"]))
        XCTAssertTrue(GenreVocabulary.hasCoreCoverage(["流行", "华语", "2000年代"]))
    }
}
