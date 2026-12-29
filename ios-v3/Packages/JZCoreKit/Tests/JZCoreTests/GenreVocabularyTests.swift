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
        XCTAssertEqual(GenreVocabulary.normalize(["Rock", "Pop", "Jazz", "Blues"]),
                       ["摇滚", "流行", "爵士"])
        XCTAssertEqual(GenreVocabulary.normalize(["Rock", "Classic Rock", "摇滚"]), ["摇滚"])
    }

    func testDisplayShowsUnknownWithoutGuessing() {
        XCTAssertEqual(GenreVocabulary.display([]), ["未分类"])
        XCTAssertEqual(GenreVocabulary.display(["摇滚"]), ["摇滚"])
        XCTAssertEqual(GenreVocabulary.display(["摇滚", "流行", "爵士", "蓝调"]),
                       ["摇滚", "流行", "爵士"])
        XCTAssertFalse(GenreVocabulary.canonicalTags.contains(GenreVocabulary.unknown))
    }
}
