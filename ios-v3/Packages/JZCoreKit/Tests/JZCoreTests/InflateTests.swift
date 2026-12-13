import XCTest
@testable import JZCore

final class InflateTests: XCTestCase {
    private func text(_ data: Data) -> String? {
        String(data: data, encoding: .utf8)
    }

    func testZlibWrappedHelloInflatesToHelloWorld() throws {
        let input = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.zlibHelloHex))
        let output = try Inflate.decompress(input)
        XCTAssertEqual(text(output), "hello world",
                       "zlib 包装解出 \(output.count) 字节：\(text(output) ?? "nil")")
    }

    func testRawDeflateHelloInflatesToHelloWorld() throws {
        let input = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.rawDeflateHelloHex))
        let output = try Inflate.rawDeflate(input)
        XCTAssertEqual(text(output), "hello world",
                       "裸 deflate 解出 \(output.count) 字节：\(text(output) ?? "nil")")
    }

    func testDecompressAlsoAcceptsBareDeflate() throws {
        let input = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.rawDeflateHelloHex))
        let output = try Inflate.decompress(input)
        XCTAssertEqual(text(output), "hello world",
                       "无 zlib 头时 decompress 解出：\(text(output) ?? "nil")")
    }

    func testZlibWrappedAndRawDeflateYieldTheSameBytes() throws {
        let wrapped = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.zlibHelloHex))
        let raw = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.rawDeflateHelloHex))
        let fromWrapped = try Inflate.decompress(wrapped)
        let fromRaw = try Inflate.decompress(raw)
        XCTAssertEqual([UInt8](fromWrapped), [UInt8](fromRaw),
                       "zlib 包装 \(fromWrapped.count) 字节 / 裸流 \(fromRaw.count) 字节")
    }

    func testStoredDeflateBlockInflatesToHelloWorld() throws {
        let input = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.storedDeflateHelloHex))
        let output = try Inflate.rawDeflate(input)
        XCTAssertEqual(text(output), "hello world",
                       "stored 块解出 \(output.count) 字节：\(text(output) ?? "nil")")
    }

    func testFixedHuffmanBlockInflatesToHelloWorld() throws {
        let input = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.fixedDeflateHelloHex))
        let output = try Inflate.rawDeflate(input)
        XCTAssertEqual(text(output), "hello world",
                       "fixed Huffman 块解出 \(output.count) 字节：\(text(output) ?? "nil")")
    }

    func testDynamicHuffmanBlockInflatesToFixtureText() throws {
        let input = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.dynamicDeflateTextHex))
        let output = try Inflate.rawDeflate(input)
        XCTAssertEqual(text(output), LyricsTestVectors.dynamicDeflateText,
                       "dynamic Huffman 解出 \(output.count) 字节，期望 \(LyricsTestVectors.dynamicDeflateText.utf8.count) 字节")
    }

    func testZlibWrapperIsStrippedBeforeDynamicBody() throws {
        let raw = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.dynamicDeflateTextHex))
        let zlib = Data([0x78, 0xDA] + raw)
        let output = try Inflate.decompress(zlib)
        XCTAssertEqual(text(output), LyricsTestVectors.dynamicDeflateText,
                       "补 zlib 头后解出 \(output.count) 字节")
    }

    func testTrailingBytesAfterFinalBlockAreIgnored() throws {
        let raw = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.rawDeflateHelloHex))
        let withTrailer = raw + Data([0x00, 0x01, 0x02, 0x03])
        let output = try Inflate.rawDeflate(withTrailer)
        XCTAssertEqual(text(output), "hello world",
                       "带 4 字节尾随数据解出 \(output.count) 字节")
    }

    func testEmptyInputThrowsDecodeFailed() {
        XCTAssertThrowsError(try Inflate.rawDeflate(Data())) { error in
            XCTAssertEqual(error as? AppFailure, .decodeFailed)
        }
    }

    func testTruncatedDeflateThrowsDecodeFailed() {
        let full = LyricsTestVectors.hexBytes(LyricsTestVectors.rawDeflateHelloHex)
        let truncated = Data(full.dropLast(2))
        XCTAssertThrowsError(try Inflate.rawDeflate(truncated)) { error in
            XCTAssertEqual(error as? AppFailure, .decodeFailed,
                           "截断 2 字节后仍解出内容，说明截断没被发现")
        }
    }

    func testStoredBlockWithBrokenLengthThrowsDecodeFailed() {
        let broken = Data([0x01, 0x0B, 0x00, 0x00, 0x00,
                           0x68, 0x65, 0x6C, 0x6C, 0x6F])
        XCTAssertThrowsError(try Inflate.rawDeflate(broken)) { error in
            XCTAssertEqual(error as? AppFailure, .decodeFailed)
        }
    }

    func testOutputBeyondPolicyLimitThrowsDecodeFailed() {
        let input = Data(LyricsTestVectors.hexBytes(LyricsTestVectors.zeroNineMegabyteDeflateHex))
        XCTAssertThrowsError(try Inflate.rawDeflate(input)) { error in
            XCTAssertEqual(error as? AppFailure, .decodeFailed,
                           "9,000,000 字节输出应超过 \(LyricsPolicies.inflateMaximumOutputBytes) 上限")
        }
    }

    func testPolicyLimitStaysAtEightMebibytes() {
        XCTAssertEqual(LyricsPolicies.inflateMaximumOutputBytes, 8 * 1024 * 1024)
    }
}
