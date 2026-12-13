import XCTest
import JZCore
@testable import JZDomain

final class KugouSignatureTests: XCTestCase {
    private let mid = "abcdef0123456789"

    func testSearchSongQueryMatchesLegacyVectorByteForByte() {
        let query = KugouSignature.query(
            params: [("sorttype", "0"), ("keyword", "晴天 周杰伦"),
                     ("pagesize", "20"), ("page", "1")],
            module: "SearchSong", mid: mid, clientTime: 1_700_000_000
        )
        XCTAssertEqual(
            query,
            "appid=3116&clienttime=1700000000&clientver=11070&dfid=-&iscorrection=1"
            + "&keyword=%E6%99%B4%E5%A4%A9%20%E5%91%A8%E6%9D%B0%E4%BC%A6"
            + "&mid=abcdef0123456789&page=1&pagesize=20&platform=AndroidFilter"
            + "&sorttype=0&token=&userid=0&uuid=-&signature=cfeaa7ca4091ae75a4ca48e2517baa4f"
        )
    }

    func testLyricQueryMatchesLegacyVectorByteForByte() {
        let query = KugouSignature.query(
            params: [("album_audio_id", "123456"), ("duration", "269000"),
                     ("hash", "abc123def456"), ("keyword", "周杰伦 - 晴天"),
                     ("lrctxt", "1"), ("man", "no")],
            module: "Lyric", mid: "whatever", clientTime: 1_700_000_000
        )
        XCTAssertEqual(
            query,
            "album_audio_id=123456&appid=3116&clientver=11070&duration=269000"
            + "&hash=abc123def456&keyword=%E5%91%A8%E6%9D%B0%E4%BC%A6%20-%20%E6%99%B4%E5%A4%A9"
            + "&lrctxt=1&man=no&signature=64b79f297b3b5e6b86992ebbdd761310"
        )
    }

    func testPercentEncodeKeepsUnreservedAndUppercasesHex() {
        XCTAssertEqual(KugouSignature.percentEncode("aA0-._~"), "aA0-._~")
        XCTAssertEqual(KugouSignature.percentEncode(" "), "%20")
        XCTAssertEqual(KugouSignature.percentEncode("晴"), "%E6%99%B4")
    }

    func testMD5MatchesKnownVectors() {
        XCTAssertEqual(Digest.md5Hex(""), "d41d8cd98f00b204e9800998ecf8427e")
        XCTAssertEqual(Digest.md5Hex("abc"), "900150983cd24fb0d6963f7d28e17f72")
        XCTAssertEqual(Digest.md5Hex("The quick brown fox jumps over the lazy dog"),
                       "9e107d9d372bb6826bd81d3542a419d6")
    }
}
