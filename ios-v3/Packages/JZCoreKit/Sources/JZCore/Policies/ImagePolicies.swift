import Foundation

/// 远程图片加载结果（图片管线唯一返回值；失败不缓存，占位由视图决定）。
public enum ImageLoadResult: Equatable, Sendable {
    case data(Data)
    case failed(AppFailure)
}

/// 远程图片加载端口（FR-HOME-009 前置）：视图只依赖本协议，网络/缓存实现在 `JZPlatform`。
public protocol RemoteImageLoading: Sendable {
    /// 加载一张远程图片并返回可展示字节。
    /// - Parameters:
    ///   - urlString: 原始封面/头像地址（实现端先用 `ImagePolicy.upgradedURLString` 归一化）。
    ///   - maxPixel: 期望解码边长上限；缓存键只按 URL，避免同一张图因尺寸不同重复下载。
    func load(urlString: String, maxPixel: Int) async -> ImageLoadResult
}

/// 图片管线唯一策略源：地址归一化、缓存键、大小/类型校验与缓存上限（G01 豁免位置）。
public enum ImagePolicy {
    /// 单图字节上限（6 MB）：超过视为异常/非图片响应，不缓存也不展示。
    public static let maxBytes = 6_000_000
    /// 内存缓存条数上限（覆盖一页 100 行 + 模块卡片）。
    public static let memoryCountLimit = 120
    /// 磁盘缓存文件数上限（`Library/Caches/Images/<md5>`）。
    public static let maxDiskFiles = 300
    /// 展示层默认解码边长上限（大图场景可单独传更大值）。
    public static let defaultMaxPixel = 1200
    /// 图片请求 UA（手机 Safari）与 Accept：部分源对默认 UA 返回 HTML/403。
    public static let requestUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    public static let requestAccept = "image/*,*/*"

    private static let legacyCDNHost = "img1.kwcdn.kuwo.cn"
    private static let mappedCDNHost = "img1.kuwo.cn"

    private static let jpegMagic: [UInt8] = [0xFF, 0xD8, 0xFF]
    private static let pngMagic: [UInt8] = [0x89, 0x50, 0x4E, 0x47]
    private static let gifMagic: [UInt8] = [0x47, 0x49, 0x46, 0x38]
    private static let bmpMagic: [UInt8] = [0x42, 0x4D]
    private static let riffMagic: [UInt8] = [0x52, 0x49, 0x46, 0x46]
    private static let webpMagic: [UInt8] = [0x57, 0x45, 0x42, 0x50]
    private static let ftypMagic: [UInt8] = [0x66, 0x74, 0x79, 0x70]
    private static let heifBrands: Set<String> = [
        "heic", "heix", "hevc", "hevx", "heim", "heis", "hevm", "hevs", "heif", "mif1", "msf1",
    ]

    /// 归一化远程图片地址：trim；空/非 http(s)/无 host/含空白 → nil；
    /// `http://` 升级为 `https://`；`img1.kwcdn.kuwo.cn` 映射到 `img1.kuwo.cn`（保留路径与查询）。
    public static func upgradedURLString(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        guard var components = URLComponents(string: trimmed) else { return nil }
        guard let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        guard let host = components.host, !host.isEmpty else { return nil }
        components.scheme = "https"
        if host.lowercased() == legacyCDNHost {
            components.host = mappedCDNHost
        }
        return components.url?.absoluteString
    }

    /// 缓存键：URL 字符串的 MD5 hex（内存与磁盘共用；磁盘文件名即 `<key>`）。
    public static func cacheKey(for urlString: String) -> String {
        Digest.md5Hex(urlString)
    }

    /// 按魔数判断是否受支持图片（JPEG/PNG/GIF/WebP/HEIC-HEIF/BMP）；
    /// 空体、HTML/JSON/纯文本/未知格式一律 false。
    public static func isImageData(_ data: Data) -> Bool {
        let bytes = [UInt8](data.prefix(12))
        guard !bytes.isEmpty else { return false }
        if bytes.starts(with: jpegMagic) { return true }
        if bytes.starts(with: pngMagic) { return true }
        if bytes.starts(with: gifMagic) { return true }
        if bytes.starts(with: bmpMagic) { return true }
        if bytes.count >= 12,
           Array(bytes[0..<4]) == riffMagic,
           Array(bytes[8..<12]) == webpMagic { return true }
        if bytes.count >= 12, Array(bytes[4..<8]) == ftypMagic {
            let brand = String(bytes: bytes[8..<12], encoding: .ascii)?.lowercased() ?? ""
            return heifBrands.contains(brand)
        }
        return false
    }

    /// 可缓存 = 合法图片魔数 且 体积不超过 `maxBytes`。
    public static func isCacheable(_ data: Data) -> Bool {
        data.count <= maxBytes && isImageData(data)
    }
}
