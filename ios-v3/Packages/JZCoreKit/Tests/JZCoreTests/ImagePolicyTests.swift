import XCTest
@testable import JZCore

final class ImagePolicyTests: XCTestCase {
    // MARK: - URL 归一化（https 升级 / host 映射 / 非法）

    func testUpgradedURLStringUpgradesHTTPToHTTPS() {
        XCTAssertEqual(ImagePolicy.upgradedURLString("http://example.com/a.jpg"),
                       "https://example.com/a.jpg")
        XCTAssertEqual(ImagePolicy.upgradedURLString("http://img4.kuwo.cn/star/photo/1.jpg"),
                       "https://img4.kuwo.cn/star/photo/1.jpg")
        XCTAssertEqual(ImagePolicy.upgradedURLString("HTTP://example.com/a.png"),
                       "https://example.com/a.png")
    }

    func testUpgradedURLStringKeepsHTTPS() {
        XCTAssertEqual(ImagePolicy.upgradedURLString("https://example.com/a.jpg"),
                       "https://example.com/a.jpg")
        XCTAssertEqual(ImagePolicy.upgradedURLString("https://img4.kuwo.cn/a.jpg?param=300y300"),
                       "https://img4.kuwo.cn/a.jpg?param=300y300")
    }

    func testUpgradedURLStringMapsLegacyCDNHost() {
        XCTAssertEqual(ImagePolicy.upgradedURLString("https://img1.kwcdn.kuwo.cn/a.jpg"),
                       "https://img1.kuwo.cn/a.jpg")
        XCTAssertEqual(ImagePolicy.upgradedURLString("http://img1.kwcdn.kuwo.cn/a.jpg"),
                       "https://img1.kuwo.cn/a.jpg")
        XCTAssertEqual(ImagePolicy.upgradedURLString("http://img1.kwcdn.kuwo.cn/a.jpg?x=1#f"),
                       "https://img1.kuwo.cn/a.jpg?x=1#f")
        XCTAssertEqual(ImagePolicy.upgradedURLString("https://img1.kwcdn.kuwo.cn"),
                       "https://img1.kuwo.cn")
        XCTAssertEqual(ImagePolicy.upgradedURLString("https://IMG1.KWCDN.KUWO.CN/x.jpg"),
                       "https://img1.kuwo.cn/x.jpg")
    }

    func testUpgradedURLStringPreservesPathQueryAndFragment() {
        XCTAssertEqual(
            ImagePolicy.upgradedURLString(
                "https://img1.kwcdn.kuwo.cn/star/photo/2020/1.jpg?param=300y300#top"),
            "https://img1.kuwo.cn/star/photo/2020/1.jpg?param=300y300#top"
        )
        // 只做精确 host 映射，不误伤前缀相同/后缀不同的 host。
        XCTAssertEqual(
            ImagePolicy.upgradedURLString("https://img1.kwcdn.kuwo.cn.example.com/a.jpg"),
            "https://img1.kwcdn.kuwo.cn.example.com/a.jpg"
        )
        XCTAssertEqual(
            ImagePolicy.upgradedURLString("https://kwcdn.kuwo.cn/a.jpg"),
            "https://kwcdn.kuwo.cn/a.jpg"
        )
    }

    func testUpgradedURLStringTrimsWhitespace() {
        XCTAssertEqual(ImagePolicy.upgradedURLString("  https://img1.kwcdn.kuwo.cn/a.jpg  "),
                       "https://img1.kuwo.cn/a.jpg")
        XCTAssertEqual(ImagePolicy.upgradedURLString("\n\thttps://example.com/a.jpg\n"),
                       "https://example.com/a.jpg")
        XCTAssertEqual(ImagePolicy.upgradedURLString("  http://example.com/a.jpg  "),
                       "https://example.com/a.jpg")
    }

    func testUpgradedURLStringRejectsEmptyAndNonHTTP() {
        XCTAssertNil(ImagePolicy.upgradedURLString(nil))
        XCTAssertNil(ImagePolicy.upgradedURLString(""))
        XCTAssertNil(ImagePolicy.upgradedURLString("   "))
        XCTAssertNil(ImagePolicy.upgradedURLString("\n\t"))
        let rejected = [
            "ftp://example.com/a.jpg",
            "file:///tmp/a.jpg",
            "ws://example.com/a.jpg",
            "mailto:someone@example.com",
            "javascript:alert(1)",
            "data:image/png;base64,AAAA",
            "//example.com/a.jpg",
            "img1.kuwo.cn/a.jpg",
            "/a/b.jpg",
            "not a url",
            "not-a-url",
            "https://",
            "http://",
            "http:///path",
            "https://?q=1",
            "https://example.com/a b.jpg",
        ]
        for raw in rejected {
            XCTAssertNil(ImagePolicy.upgradedURLString(raw), "应拒绝非法地址：\(raw)")
        }
    }

    // MARK: - 缓存键

    func testCacheKeyIsStableMD5Hex() {
        XCTAssertEqual(ImagePolicy.cacheKey(for: "abc"), "900150983cd24fb0d6963f7d28e17f72")
        XCTAssertEqual(ImagePolicy.cacheKey(for: ""), "d41d8cd98f00b204e9800998ecf8427e")
        let url = "https://img1.kuwo.cn/star/photo/2020/1.jpg?param=300y300"
        let key = ImagePolicy.cacheKey(for: url)
        XCTAssertEqual(key, Digest.md5Hex(url))
        XCTAssertEqual(key.count, 32)
        XCTAssertTrue(key.allSatisfy { $0.isHexDigit })
        XCTAssertEqual(ImagePolicy.cacheKey(for: url), key)
    }

    func testCacheKeyDistinguishesDifferentURLs() {
        let first = ImagePolicy.cacheKey(for: "https://img1.kuwo.cn/a.jpg")
        let second = ImagePolicy.cacheKey(for: "https://img1.kuwo.cn/b.jpg")
        let legacy = ImagePolicy.cacheKey(for: "https://img1.kwcdn.kuwo.cn/a.jpg")
        let upgraded = ImagePolicy.upgradedURLString("https://img1.kwcdn.kuwo.cn/a.jpg") ?? ""
        let upgradedKey = ImagePolicy.cacheKey(for: upgraded)
        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(first, legacy)
        XCTAssertEqual(upgradedKey, first)
        XCTAssertNotEqual(ImagePolicy.cacheKey(for: "https://img1.kuwo.cn/a.jpg"),
                          ImagePolicy.cacheKey(for: "http://img1.kuwo.cn/a.jpg"))
    }

    // MARK: - 魔数校验

    func testIsImageDataRecognizesSupportedMagicNumbers() {
        XCTAssertTrue(ImagePolicy.isImageData(Data([0xFF, 0xD8, 0xFF])))
        XCTAssertTrue(ImagePolicy.isImageData(Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])))
        XCTAssertTrue(ImagePolicy.isImageData(Data([0x89, 0x50, 0x4E, 0x47])))
        XCTAssertTrue(ImagePolicy.isImageData(
            Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D])))
        XCTAssertTrue(ImagePolicy.isImageData(Data("GIF87a".utf8)))
        XCTAssertTrue(ImagePolicy.isImageData(Data("GIF89a".utf8)))
        XCTAssertTrue(ImagePolicy.isImageData(Data("GIF8".utf8)))
        XCTAssertTrue(ImagePolicy.isImageData(webpData()))
        XCTAssertTrue(ImagePolicy.isImageData(heifData(brand: "heic")))
        XCTAssertTrue(ImagePolicy.isImageData(heifData(brand: "heix")))
        XCTAssertTrue(ImagePolicy.isImageData(heifData(brand: "mif1")))
        XCTAssertTrue(ImagePolicy.isImageData(heifData(brand: "msf1")))
        XCTAssertTrue(ImagePolicy.isImageData(Data([0x42, 0x4D])))
        XCTAssertTrue(ImagePolicy.isImageData(Data("BM".utf8) + Data([0x36, 0x00, 0x00, 0x00])))
    }

    func testIsImageDataRejectsNonImagePayloads() {
        let rejected: [(String, Data)] = [
            ("空", Data()),
            ("空白", Data("   \n".utf8)),
            ("HTML", Data("<html><body>404 Not Found</body></html>".utf8)),
            ("HTML 小写", Data("<!doctype html><title>error</title>".utf8)),
            ("JSON 对象", Data("{\"error\":\"not found\"}".utf8)),
            ("JSON 数组", Data("[1,2,3]".utf8)),
            ("纯文本", Data("not an image".utf8)),
            ("SVG", Data("<svg xmlns=\"http://www.w3.org/2000/svg\"></svg>".utf8)),
            ("MP4 ftyp", Data([0x00, 0x00, 0x00, 0x18]) + Data("ftypisom".utf8)),
            ("RIFF WAVE", Data("RIFF".utf8) + Data([0x24, 0, 0, 0]) + Data("WAVE".utf8)),
            ("零字节", Data([0x00])),
            ("单字节 0xFF", Data([0xFF])),
        ]
        for (name, data) in rejected {
            XCTAssertFalse(ImagePolicy.isImageData(data), "应拒绝非图片：\(name)")
        }
    }

    func testIsImageDataRejectsTruncatedAndMisplacedMagic() {
        XCTAssertFalse(ImagePolicy.isImageData(Data([0xFF, 0xD8])))
        XCTAssertFalse(ImagePolicy.isImageData(Data([0xFF, 0xD8, 0xE0])))
        XCTAssertFalse(ImagePolicy.isImageData(Data([0x89, 0x50, 0x4E])))
        XCTAssertFalse(ImagePolicy.isImageData(Data([0x89, 0x50, 0x4E, 0x48])))
        XCTAssertFalse(ImagePolicy.isImageData(Data("GIF7".utf8)))
        XCTAssertFalse(ImagePolicy.isImageData(Data("GIF".utf8)))
        XCTAssertFalse(ImagePolicy.isImageData(Data("RIFF".utf8)))
        XCTAssertFalse(ImagePolicy.isImageData(Data("WEBP".utf8)))
        XCTAssertFalse(ImagePolicy.isImageData(
            Data("RIFF".utf8) + Data([0x24, 0, 0, 0]) + Data("WEBQ".utf8)))
        // ftyp 必须在偏移 4（HEIF/MP4 容器头），不能只在开头出现。
        XCTAssertFalse(ImagePolicy.isImageData(Data("ftypheic".utf8)))
        // 长度不足 12 的 ftyp 无法读出 brand。
        XCTAssertFalse(ImagePolicy.isImageData(Data([0, 0, 0, 0x18]) + Data("ftyp".utf8)))
        XCTAssertFalse(ImagePolicy.isImageData(Data("B".utf8)))
    }

    // MARK: - 大小与可缓存性

    func testIsCacheableAcceptsImagesUpToMaxBytes() {
        XCTAssertTrue(ImagePolicy.isCacheable(Data([0xFF, 0xD8, 0xFF])))
        XCTAssertTrue(ImagePolicy.isCacheable(Data("GIF89a".utf8)))
        XCTAssertTrue(ImagePolicy.isCacheable(webpData()))
        XCTAssertTrue(ImagePolicy.isCacheable(heifData(brand: "heic")))
    }

    func testIsCacheableAcceptsExactMaxBytes() {
        var data = Data([0xFF, 0xD8, 0xFF])
        data.append(Data(count: ImagePolicy.maxBytes - data.count))
        XCTAssertEqual(data.count, ImagePolicy.maxBytes)
        XCTAssertTrue(ImagePolicy.isImageData(data))
        XCTAssertTrue(ImagePolicy.isCacheable(data))
    }

    func testIsCacheableRejectsOversizedEvenWithValidMagic() {
        var data = Data([0xFF, 0xD8, 0xFF])
        data.append(Data(count: ImagePolicy.maxBytes - data.count + 1))
        XCTAssertEqual(data.count, ImagePolicy.maxBytes + 1)
        XCTAssertTrue(ImagePolicy.isImageData(data))
        XCTAssertFalse(ImagePolicy.isCacheable(data))
    }

    func testIsCacheableRejectsNonImagePayloads() {
        XCTAssertFalse(ImagePolicy.isCacheable(Data()))
        XCTAssertFalse(ImagePolicy.isCacheable(Data("<html><body>oops</body></html>".utf8)))
        XCTAssertFalse(ImagePolicy.isCacheable(Data("{\"code\":-1}".utf8)))
        XCTAssertFalse(ImagePolicy.isCacheable(Data("plain text".utf8)))
    }

    // MARK: - 常量与结果类型

    func testPolicyConstants() {
        XCTAssertEqual(ImagePolicy.maxBytes, 6_000_000)
        XCTAssertEqual(ImagePolicy.memoryCountLimit, 120)
        XCTAssertEqual(ImagePolicy.maxDiskFiles, 300)
        XCTAssertGreaterThan(ImagePolicy.memoryCountLimit, 0)
        XCTAssertGreaterThanOrEqual(ImagePolicy.maxDiskFiles, ImagePolicy.memoryCountLimit)
        XCTAssertGreaterThan(ImagePolicy.defaultMaxPixel, 0)
        XCTAssertEqual(ImagePolicy.requestAccept, "image/*,*/*")
        XCTAssertTrue(ImagePolicy.requestUserAgent.contains("iPhone"))
        XCTAssertTrue(ImagePolicy.requestUserAgent.contains("Safari"))
    }

    func testImageLoadResultEquality() {
        XCTAssertEqual(ImageLoadResult.data(Data([1, 2, 3])), .data(Data([1, 2, 3])))
        XCTAssertNotEqual(ImageLoadResult.data(Data([1, 2, 3])), .data(Data([1, 2])))
        XCTAssertEqual(ImageLoadResult.failed(.decodeFailed), .failed(.decodeFailed))
        XCTAssertNotEqual(ImageLoadResult.failed(.decodeFailed), .failed(.timeout))
        XCTAssertNotEqual(ImageLoadResult.data(Data()), .failed(.decodeFailed))
    }

    func testRemoteImageLoadingProtocolContract() async {
        let loader: any RemoteImageLoading = StubImageLoader(
            result: .data(Data([0xFF, 0xD8, 0xFF])))
        let loaded = await loader.load(urlString: "https://example.com/a.jpg",
                                       maxPixel: ImagePolicy.defaultMaxPixel)
        XCTAssertEqual(loaded, .data(Data([0xFF, 0xD8, 0xFF])))

        let failing: any RemoteImageLoading = StubImageLoader(result: .failed(.decodeFailed))
        let failed = await failing.load(urlString: "https://example.com/b.jpg", maxPixel: 0)
        XCTAssertEqual(failed, .failed(.decodeFailed))
    }

    // MARK: - Helpers

    private func webpData() -> Data {
        Data("RIFF".utf8) + Data([0x24, 0x00, 0x00, 0x00]) + Data("WEBP".utf8)
            + Data("VP8 ".utf8)
    }

    private func heifData(brand: String) -> Data {
        Data([0x00, 0x00, 0x00, 0x18]) + Data("ftyp".utf8) + Data(brand.utf8)
    }
}

private struct StubImageLoader: RemoteImageLoading {
    let result: ImageLoadResult

    func load(urlString: String, maxPixel: Int) async -> ImageLoadResult {
        result
    }
}
